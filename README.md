# CloudOps – Production-Grade GitOps Deployment Platform on AWS

A beginner-friendly, security-focused **GitOps CI/CD & Kubernetes platform** demonstrating how an application travels safely from a developer's Pull Request to Kubernetes (locally on **Kind**, and cloud-ready for **AWS EKS**) with **GitHub Actions**, **Docker**, **Trivy**, **Gitleaks**, **GitHub OIDC**, **Amazon ECR**, **Terraform (`v1.17.2`)**, **Helm**, **ArgoCD**, **Prometheus**, **Grafana**, and **CloudWatch Logs**.

---

## Architecture Overview

```mermaid
flowchart LR
    Dev["Developer"] -->|"PR & Merge to main"| AppRepo["GitHub: cloudops-app"]
    AppRepo -->|"Triggers"| CI["GitHub Actions CI<br/>(SHA-pinned)"]
    CI -->|"pytest, Gitleaks, Trivy, SonarQube"| Gates["Quality & Security Gates"]
    Gates -->|"Docker Build & Trivy Scan"| ECR["Amazon ECR (ap-south-1)<br/>via Keyless OIDC"]
    Gates -->|"Update sha-xxxxxxx tag"| GitOpsRepo["GitHub: cloudops-gitops"]
    GitOpsRepo <-->|"Pull & Reconcile"| Argo["ArgoCD (Kind / EKS)"]
    Argo -->|"Helm Deploy"| Pods["CloudOps Flask API Pods"]
    Pods -->|"/metrics"| Prom["Prometheus & Grafana"]
    Pods -->|"JSON stdout"| CW["AWS CloudWatch Logs"]
    TF["Terraform v1.17.2<br/>+ S3 Native Lock (.tflock)"] -->|"Provisions"| AWS["AWS VPC, ECR, IAM OIDC, EKS"]
```

For full design details and decisions, see [docs/architecture.md](docs/architecture.md), [docs/decisions.md](docs/decisions.md), and [docs/PROJECT-UNDERSTANDING-GUIDE.md](docs/PROJECT-UNDERSTANDING-GUIDE.md).

---

## Repository Structure

Application code and Kubernetes deployment state are separated into two independent Git repositories inside this platform workspace:

```text
devops project 2026/
|-- cloudops-app/                  # Git Repo #1: Flask API, tests, Dockerfile, CI workflow
|-- cloudops-gitops/               # Git Repo #2: Helm chart, dev/eks-dev values, ArgoCD manifests
|-- terraform/                     # AWS IaC (bootstrap S3 state, VPC, ECR, GitHub OIDC, EKS)
|-- kubernetes/local/              # Kind 2-node config & local ArgoCD test Application
|-- monitoring/                    # Prometheus Helm values, Grafana dashboard JSON, Alert rules
|-- security/                      # Reference Trivy & SonarQube policies
|-- scripts/                       # setup.sh, verify.sh, aws-preflight.sh, cleanup-local.sh
|-- docs/                          # Architecture, ADRs, learning notes (Phase 0-11), master guide
|-- Makefile                       # Developer workflow shortcuts
```

---

## Pinned Tool Versions

| Tool | Pinned / Verified Version | Purpose |
| :--- | :--- | :--- |
| **Terraform** | `1.17.2` | AWS infrastructure & S3 native state locking (`use_lockfile = true`) |
| **Docker Desktop** | `4.100.1` (Engine `29.9.3`) | Local container builds & Kind runtime |
| **Kind** | `v0.33.0` (K8s `v1.37.0`) | Zero-cost local Kubernetes cluster |
| **kubectl** | `v1.37.2` | Kubernetes cluster CLI |
| **Helm** | `v4.3.2` | Kubernetes packaging, upgrades & rollbacks |
| **ArgoCD** | `v3.6.3` | Declarative GitOps continuous delivery |
| **Trivy / Gitleaks** | `v0.76.2` / `v8.30.1` | Vulnerability, IaC misconfig, and secret scanning |
| **AWS CLI / gh CLI** | `2.x` / `2.106.0` | AWS & GitHub CLI automation |

---

## Quickstart (Local End-to-End Verification — \$0.00)

### 1. Install CLI Tools (Ubuntu WSL2)
```bash
bash scripts/setup.sh
```
*(On Windows, install Docker Desktop onto `D:` if `C:` is tight and enable **Settings → Resources → WSL integration → Ubuntu**.)*

### 2. Run Application Tests & Hardened Container
```bash
cd cloudops-app
python3 -m venv .venv && source .venv/bin/activate
pip install -r requirements-dev.txt
pytest -v

docker build -t cloudops-api:0.1.0 .
docker run -d --name cloudops-test -p 18080:8080 cloudops-api:0.1.0
curl http://127.0.0.1:18080/health
docker rm -f cloudops-test
```

### 3. Run Security, Terraform & Helm Verification
```bash
bash scripts/verify.sh
```

### 4. Spin Up Local Kind + Helm + ArgoCD + Prometheus/Grafana
```bash
make kind-up
kind load docker-image cloudops-api:0.1.0 --name cloudops-local

# Deploy via ArgoCD (or Helm directly)
kubectl create namespace argocd
kubectl apply -n argocd --server-side --force-conflicts -f https://raw.githubusercontent.com/argoproj/argo-cd/v3.6.3/manifests/install.yaml

# Deploy Prometheus & Grafana monitoring stack
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts
helm upgrade --install monitoring prometheus-community/kube-prometheus-stack \
  --namespace monitoring --create-namespace -f monitoring/prometheus/values-kind.yaml --wait
kubectl apply -f monitoring/alerts/cloudops-alerts.yaml
```
- App endpoint (Kind NodePort): `http://127.0.0.1:8080/` (`/health`, `/ready`, `/metrics`)
- Grafana UI (Kind NodePort): `http://127.0.0.1:30300/` (import `monitoring/grafana/cloudops-dashboard.json`)

### 5. Local Cleanup
```bash
make kind-down
```

---

## AWS Cost Estimate (`ap-south-1`) & Safe Teardown

| Phase / Resource | Estimated Cost | Guardrail |
| :--- | :--- | :--- |
| Local Kind, Docker, CI, Security Scans | **\$0.00** | Always develop & test locally first |
| Terraform S3 State Bucket + ECR (<1 GB) | **< \$0.10 / month** | SSE-S3 (`AES256`) + 10-image ECR lifecycle |
| Short-Lived EKS Demo (~2 hours) | **~\$0.50 – \$0.70 total** | `enable_eks = false` & `enable_nat_gateway = false` by default; `ClusterIP` + `port-forward` instead of ALB |

### Verified AWS Teardown Order (Never Leave EKS or NAT GW Running)
1. Remove Kubernetes workloads/LoadBalancers first (`kubectl delete application cloudops-dev -n argocd`).
2. Run `terraform plan -destroy -var-file=environments/dev/dev.tfvars` and review every resource before running `terraform destroy`.
3. Verify zero active billable resources remain:
   ```bash
   aws eks list-clusters --region ap-south-1
   aws ec2 describe-nat-gateways --region ap-south-1 --filter Name=state,Values=available
   aws elbv2 describe-load-balancers --region ap-south-1
   ```
4. Keep the `terraform/bootstrap/` S3 state bucket until you confirm the main stack is 100% destroyed.

---

## Learning Notes & Interview Prep

- [Phase 0 – Planning & Environment Validation](docs/learning-notes/phase-0.md)
- [Phase 1 – Flask API & Git Workflow](docs/learning-notes/phase-1.md)
- [Phase 2 – Hardened Docker Containerization](docs/learning-notes/phase-2.md)
- [Phase 3 – GitHub Actions CI & Security Gates](docs/learning-notes/phase-3.md)
- [Phase 4 – Terraform & AWS Infrastructure](docs/learning-notes/phase-4.md)
- [Phase 5 – Amazon ECR & GitHub OIDC](docs/learning-notes/phase-5.md)
- [Phase 6 – Kubernetes (Kind) & Helm](docs/learning-notes/phase-6.md)
- [Phase 7 – ArgoCD & GitOps Reconciliation](docs/learning-notes/phase-7.md)
- [Phase 8 – AWS EKS Cloud Demo Runbook](docs/learning-notes/phase-8.md)
- [Phase 9 – Prometheus, Grafana & CloudWatch](docs/learning-notes/phase-9.md)
- [Phase 10 – Failure Simulation & Rollback (34.84s MTTR)](docs/learning-notes/phase-10.md)
- [Phase 11 – Portfolio & Presentation](docs/learning-notes/phase-11.md)
- [Master Project Understanding & 7-Day Interview Guide](docs/PROJECT-UNDERSTANDING-GUIDE.md)
- [3–5 Minute Demo Script & Screenshots Checklist](docs/demo-script.md)
