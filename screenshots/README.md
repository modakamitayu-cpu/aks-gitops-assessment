# Evidence checklist (capture real screenshots yourself)
No screenshots are prefilled. Include the local time or UTC clock, clear labels, and redact passwords, tokens, secret values and sensitive account information. Use PNG files.

01-local-browser.png — localhost:8080 homepage
02-docker-build.png — successful docker build
03-acr-push.png — GitHub Actions push output with digest
04-ci-success.png — both GitHub Actions jobs successful
05-kubectl-apply.png — kubectl apply -k gitops output (one-time bootstrap before Argo adoption)
06-pods-running.png — kubectl get pods -n assessment -o wide; 2/2 replicas healthy
07-service.png — kubectl get svc -n assessment; external IP
08-argocd-sync.png — Argo CD Synced + Healthy dashboard
09-aks-homepage.png — public application homepage
10-api-health.png — /api/health UP, secretRequired true, secretMounted true
11-keyvault-metadata.png — vault secret NAME only (do not reveal value)
12-gitops-update.png — new app release synced automatically after source commit
13-self-heal.png — optional drift test returning to 2 replicas
