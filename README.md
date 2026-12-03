# AKS GitOps DevOps assessment

Spring Boot 3.5.16 / Java 17 → Maven → Docker → GitHub Actions → ACR → Git digest commit → Argo CD → AKS. Azure Key Vault CSI mounts a demo secret via workload identity; `/api/health` reports availability only. GitHub CI has no AKS access.

## 0. Prerequisites and lab boundaries
Use Bash (Linux or WSL2 on Windows), Java 17, Maven 3.9+, Docker with daemon running, Git, GitHub CLI (`gh`), Azure CLI, kubectl, Python 3 and OpenSSL. Use a dedicated Azure subscription/resource group with quota for 2 Linux nodes, permission to create AKS, ACR, vault, identities and role assignments (e.g. Contributor plus appropriately scoped RBAC administrator). Register required Azure providers if prompted. Check `az account show` and regional SKU quota. This lab incurs VM, disk, registry, public IP, load balancer and other charges. AKS Free tier does not mean free nodes. Public HTTP is for a disposable non-sensitive demo only; production needs TLS, restricted network access, hardened RBAC and reviewed supply-chain pins.

The instructions assume a new, empty GitHub repository, branch `main`, with Actions enabled. Use a public repository for simple Argo CD setup only if you are comfortable sharing the source and non-secret Azure IDs. For private repositories, configure read-only repository access in Argo CD before creating the Application (step 5). No actual credentials belong in Git. Review Actions versions and pin to reviewed commit SHAs for production. The `stable` Argo CD install reference is intentionally a lab default; record the resolved release or use a reviewed tag.

## 1. Run locally (screenshots 01–02)
From the extracted project root:

```bash
mvn -B verify
mvn spring-boot:run
```

Open http://localhost:8080 and http://localhost:8080/api/health (local mode shows `secretRequired:false`). Stop the Maven server with Ctrl+C, then:

```bash
docker build -t assessment-app:local .
docker run --rm -p 8080:8080 assessment-app:local
```

Test `/api/hello` and `/api/health`; stop the container. The Dockerfile builds a jar in a Maven stage and runs only the JRE and jar as a nonroot user. CI executes tests separately before image build.

## 2. Prepare GitHub and Azure
Create an empty repo in GitHub (no generated README). Alternatively `gh repo create YOUR_OWNER/aks-gitops-assessment --private` (replace the owner; use `--public` only by choice). Do not push yet.

```bash
az login
az account set --subscription YOUR_SUBSCRIPTION_ID
gh auth login
cp scripts/lab.env.example .env
# Edit .env: set your real repo, unique ACR/vault names and region
nano .env
bash scripts/provision.sh
```

This creates the resource group, standard-RBAC Basic ACR, RBAC-enabled Key Vault, two-node AKS, CSI add-on, AKS OIDC issuer and two user-assigned managed identities. The kubelet gets AcrPull through attach-acr. The CI identity gets AcrPush + Reader only on ACR, federated to this repo/main. The workload gets Key Vault Secrets User only on this vault and trusts `system:serviceaccount:assessment:assessment-sa`. Your interactive user receives Key Vault Secrets Officer to seed the lab secret. If permission or quota fails, inspect Azure errors; don't grant broad rights to CI.

```bash
bash scripts/configure.sh
```

This creates a random demo secret (never printed), sets GitHub repository variables (identifiers, not credentials), renders identity/vault/repo placeholders and creates the assessment namespace. If secret creation returns 403, allow RBAC propagation, then retry configure. The app secret is intentionally a demo value; never use your real production credentials here. Do not commit `.env`.

## 3. Initial CI and registry evidence (screenshots 03–04)

```bash
source .env
git init -b main
git add .
git status --short
git commit -m 'feat: bootstrap Spring Boot AKS GitOps assessment'
git remote add origin "https://github.com/$GITHUB_REPO.git"
git push -u origin main
```

If already in a Git repo, reuse its configured remote or clone a fresh empty repo; do not overwrite existing code. In GitHub Settings > Actions > General confirm Actions is allowed. The workflow explicitly requests `contents: write` and `id-token: write` in the publish job; org policy or branch protection may still block the bot push. For this dedicated lab allow the workflow write access to main, or use a separate GitOps repo/PR-based promotion for production. No personal access token is required for CI. GitHub OIDC variables are in Settings > Secrets and variables > Actions > Variables. GitHub token commits do not recursively trigger push workflows.

Open Actions > Build, test, scan and publish. The workflow runs on main pushes and manual dispatch; pull requests run tests only. It builds a unique commit/run-tagged image, blocks fixable CRITICAL findings with Trivy, pushes to ACR and commits an immutable digest to `gitops/deployment.yaml`. Review all scan results and remediate findings; HIGH/unfixed vulnerabilities are not gated in this lab. Do not disable the gate merely to obtain success. If main advanced before promotion, rerun on the current main; concurrent publish jobs are serialized, but GitHub can supersede pending runs. A bot push race may fail safely; rerun from current main. Azure role propagation can cause temporary auth errors.

```bash
git pull --ff-only
# This must show a real ACR image digest, NOT the placeholder:
grep 'image:' gitops/deployment.yaml
az acr repository show-tags -n "$ACR" --repository assessment-app -o table
```

## 4. One-time Kubernetes bootstrap (screenshots 05–07, 09–11)
Only do this after the CI digest commit exists and all identity placeholders are replaced. This manual apply is included solely for the assessment screenshot; after Argo adopts the resources, all changes are made in Git.

```bash
kubectl config current-context
kubectl get nodes
kubectl kustomize gitops
kubectl apply -k gitops
kubectl -n assessment rollout status deployment/assessment-app --timeout=300s
kubectl -n assessment get pods -o wide
kubectl -n assessment get svc assessment-service -w
```

Wait for the external IP and stop the watch. Visit `http://EXTERNAL_IP/` and `/api/health` in your browser. Expected: HTTP 200 and `status:UP`, `secretRequired:true`, `secretMounted:true`. If the public service cannot be provisioned, use `kubectl -n assessment port-forward svc/assessment-service 8080:80` and document the limitation (public IP is the preferred lab proof). Check secret metadata without its value:

```bash
az keyvault secret list --vault-name "$KV" --query '[].{name:name,enabled:attributes.enabled}' -o table
kubectl -n assessment get secretproviderclasspodstatus
```

The CSI mount is read-only and no Kubernetes Secret containing the application value is created by these manifests. The demo health endpoint checks the presence of a nonempty readable file, not the correctness of a real credential. Never `cat` the secret or screenshot it. Optional rotation: enable the CSI add-on's secret rotation per Microsoft docs; the application rereads file metadata on every health request.

## 5. Install and configure Argo CD (screenshot 08)

```bash
bash scripts/install-argocd.sh
# Terminal A: keep the port-forward running
kubectl -n argocd port-forward svc/argocd-server 8081:443
```

In terminal B, privately obtain the initial admin password (do not capture in screenshots):

```bash
kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d; echo
```

Open https://localhost:8081 (the default certificate is self-signed; verify you are using your local port-forward), login as `admin`, change the initial password, and delete the initial admin Secret after changing it. Keep the UI local, not public. If using a private GitHub repo, use Argo CD Settings > Repositories > Connect repo; choose HTTPS with a fine-grained read-only token limited to this repo, or preferably a read-only SSH deploy key. For SSH change `repoURL` in argocd/application.yaml to `git@github.com:OWNER/REPO.git`, commit the change and pull the latest state. Argo CD stores repo access credentials in a Kubernetes Secret; configure access separately from the application Key Vault and never commit them. If using a public repo, no repo credential is needed.

```bash
kubectl apply -f argocd/application.yaml
kubectl -n argocd get application assessment-app -w
```

Argo CD reads the `gitops` folder on main, applies it to the assessment namespace and reconciles drift using automated sync, prune and selfHeal. The existing manually created resources will be adopted; there is no competing deployment controller. Verify `Synced` and `Healthy` in the dashboard, then capture screenshot 08.

## 6. Prove automatic deployment and self-heal (screenshots 12–13)

```bash
git pull --ff-only
# Edit the release string in ApiController.java from v1 to v2.
git add src/main/java/com/example/assessment/ApiController.java
git commit -m 'feat: release v2 for GitOps verification'
git push
```

Watch CI build/push and bot digest commit. Argo CD normally polls Git within a few minutes; verify the new digest in deployment and `release:v2` from `/api/hello` without manually deploying anything. If CI blocks, fix the issue first. A webhook can reduce poll delay but is optional.

```bash
kubectl -n assessment get deploy assessment-app -o jsonpath='{.spec.template.spec.containers[0].image}'; echo
kubectl -n assessment rollout status deploy/assessment-app --timeout=300s
# Optional drift demonstration, dedicated lab only:
kubectl -n assessment scale deploy/assessment-app --replicas=1
kubectl -n assessment get deploy assessment-app -w
```

Auto self-heal should restore 2 replicas. For rollback, revert the application source change on main and push; CI rebuilds the prior code and Argo deploys it. Alternatively for a true previous-image rollback, restore the known-good digest in Git using a dedicated promotion-only workflow/branch or temporarily stop CI promotion of that GitOps-only change; otherwise this lab workflow will rebuild and repromote the current source. Do not rely on `kubectl rollout undo` with self-heal enabled, because Argo will restore Git's desired state.

## 7. Troubleshooting

| Symptom | Check |
|---|---|
| Azure login OIDC fails | Exact owner/repo case and main subject, issuer, audience and CI client/tenant/subscription variables; token permission |
| ACR push denied | CI identity AcrPush + Reader at registry, propagation, actual registry server |
| CI Git push denied | Workflow contents write, repo/organization branch rules, main advanced |
| Pod ImagePullBackOff | `kubectl -n assessment describe pod POD`; check ACR digest, kubelet AcrPull; `az aks check-acr -g "$RG" -n "$AKS" --acr "$ACR"` |
| Pod FailedMount | CSI pods in kube-system, Key Vault role/tenant, pod workload label, service account client ID, federated issuer/subject, vault networking |
| Pod not Ready | `kubectl -n assessment logs POD`; check /api/health, mount status and resources |
| Service no external IP | Service events, Azure quota and network permissions |
| Argo ComparisonError | Repo URL/credentials/path/revision and CRD availability |
| Argo OutOfSync | Application conditions, auto-sync status and latest commit; don't apply conflicting live changes |

## 8. Submission and cleanup
Use `screenshots/README.md` for 13 evidence filenames and `docs/TIMELINE.md` for the schedule. Capture real proof; do not submit generated screenshots. Add your observed results, commands and any deviations to the README, commit evidence and share the GitHub repository (reviewer access if private) or ZIP with the hidden `.github` directory intact. Review `git status`, `git ls-files` and secret exposure before sharing. To avoid a new deployment for evidence-only commits, optionally add workflow paths-ignore for docs/screenshots after demonstrating every main source push.

When evidence is complete and the reviewer no longer needs a live app, delete only the dedicated resource group. This is destructive; check subscription and group first. Key Vault soft-delete may retain the vault name; AKS managed resource group cleanup may take time.

```bash
source .env
az account show -o table
az resource list -g "$RG" -o table
# Only when you are ready to delete the lab:
az group delete -n "$RG" --yes --no-wait
```

## References
- https://docs.spring.io/spring-boot/3.5/system-requirements.html
- https://learn.microsoft.com/en-us/azure/aks/cluster-container-registry-integration
- https://learn.microsoft.com/en-us/azure/aks/csi-secrets-store-identity-access
- https://learn.microsoft.com/en-us/azure/developer/github/connect-from-azure-openid-connect
- https://argo-cd.readthedocs.io/en/stable/getting_started/
- https://argo-cd.readthedocs.io/en/stable/user-guide/auto_sync/

## Validation status
Starter code was prepared and statically checked, not run against Azure or GitHub. Execute `mvn verify`, `docker build`, CI, AKS and Argo CD checks in your environment before submitting. No actual Azure resources, GitHub repository, secrets or screenshots were created for you.
