# Target schedule (IST)
Start Thursday 3 December 2026, 16:30. Target Friday 4 December 2026, 15:30. Estimated 9 hours 45 minutes of work (including a one-hour contingency) plus 45 minutes of breaks; not a guaranteed cloud completion time.

| Date / time | Work | Exit criterion |
|---|---|---|
| Dec 3 16:30–17:15 | Tools, repo and source walkthrough | Maven test passes; local homepage screenshot |
| Dec 3 17:15–18:00 | Docker build and local run | Image build screenshot, health endpoint UP |
| Dec 3 18:00–19:15 | Azure resource provisioning | AKS nodes Ready, ACR created, identities and vault created |
| Dec 3 19:15–19:30 | Break / role propagation | No secret values in logs |
| Dec 3 19:30–20:30 | Key Vault, federation, GitHub settings and initial push | CI success or actionable issue identified |
| Dec 4 09:00–10:00 | Fix CI issues / verify registry digest | Successful CI and Git commit containing image digest |
| Dec 4 10:00–11:00 | AKS bootstrap and secret mount | 2 running Pods, service IP, health UP |
| Dec 4 11:00–12:00 | Install Argo CD, application and repo access | Synced + Healthy |
| Dec 4 12:00–12:30 | Break | — |
| Dec 4 12:30–13:30 | Make v2 commit; validate auto-sync, self-heal and rollback | New image auto-deployed; Git-based rollback demonstrated |
| Dec 4 13:30–14:30 | Capture screenshots, README, review | 10+ real screenshots, no secrets |
| Dec 4 14:30–15:30 | Buffer, final validation and submission | GitHub repo / final ZIP ready |

Azure quota, RBAC propagation, GitHub policies, image vulnerabilities and AKS availability can extend this schedule. If blocked, isolate the issue and do not fake proof.
