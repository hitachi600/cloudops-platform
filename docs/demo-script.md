# CloudOps – 3–5 Minute Demo Script & Screenshots Checklist

## Screenshots Checklist (Capture After Pushing to GitHub & Running Demo)
- [ ] **GitHub Actions CI (PR + `main`):** Green `test`, `security-scan` (Gitleaks + Trivy), `docker-build-and-scan`, and `publish-ecr-and-gitops` jobs.
- [ ] **Amazon ECR Console:** Private `cloudops-api` repo showing immutable `sha-xxxxxxx` tag + `scan_on_push` status.
- [ ] **ArgoCD UI (`kubectl port-forward svc/argocd-server -n argocd 8443:443`):** `cloudops-dev` showing `Synced` + `Healthy` resource tree.
- [ ] **Grafana (`http://127.0.0.1:30300`):** `CloudOps API & Kubernetes Overview` dashboard showing live request rate, latency, pods, CPU, and memory.
- [ ] **Failure Simulation & Rollback Terminal:** `kubectl describe pod` showing `503` Unhealthy probe events + `git revert` restoring `Synced/Healthy`.
- [ ] **AWS CloudWatch & Teardown Verification (Phase 8):** Log streams in `/aws/eks/cloudops-dev-eks/cluster` and post-`destroy` CLI showing zero active clusters/NAT Gateways.

---

## 3–5 Minute Demo Script (Live Walkthrough)

### [0:00 – 0:45] Problem & Architecture
- Show [architecture.md](architecture.md) diagram.
- Explain: *"CloudOps is a GitOps deployment platform on AWS. Notice I separated `cloudops-app` (Flask API, tests, Dockerfile, CI) from `cloudops-gitops` (Helm chart, environment values, ArgoCD config) so CI never holds Kubernetes cluster credentials and rollbacks are just `git revert`."*

### [0:45 – 1:45] App, Hardened Docker & CI Security
- Open `cloudops-app/src/app.py` (point out `/health`, `/ready`, `/metrics`, JSON stdout logs) and `cloudops-app/Dockerfile` (`USER 10001:10001`, `apt-get upgrade`, stripping `pip`/`ensurepip` for 0 Trivy HIGH/CRITICAL CVEs).
- Show `cloudops-app/.github/workflows/ci.yml`: point out SHA-pinned Actions, `pytest`, Gitleaks, Trivy, and keyless GitHub OIDC (`id-token: write`) pushing immutable `sha-xxxxxxx` tags to ECR.

### [1:45 – 2:30] Terraform & Cost Controls
- Show `terraform/main.tf` and `terraform/bootstrap/main.tf` (S3 remote state with Terraform `1.17.2` native `use_lockfile = true`).
- Point out `enable_eks = false` and `enable_nat_gateway = false` in `dev.tfvars`—explaining how local Kind costs `\$0` and short-lived EKS demos in `ap-south-1` cost under `\$1`.

### [2:30 – 3:45] Live Kubernetes, ArgoCD & Observability (Kind)
- Run `kubectl get pods -n cloudops-dev` and `curl http://127.0.0.1:8080/health` + `/metrics`.
- Show ArgoCD status (`kubectl get application cloudops-dev -n argocd` -> `Synced/Healthy`) and explain how manual drift (`kubectl scale --replicas=1`) is healed automatically by `selfHeal: true`.
- Open Grafana (`http://127.0.0.1:30300`) showing `CloudOps API & Kubernetes Overview` panels updating from Prometheus scrapes.

### [3:45 – 4:30] Failure Simulation, Rollback & Clean Teardown
- Explain the Phase 10 `0.2.2-broken` `503` simulation: Kubernetes held existing `0.1.0` pods healthy via `readinessProbe`, `kubectl describe pod` exposed the `503` probe failure, and `git revert` restored `Synced/Healthy` in **`34.84 seconds`**.
- Close with safe teardown (`scripts/cleanup-local.sh` locally, `terraform destroy` on AWS).
