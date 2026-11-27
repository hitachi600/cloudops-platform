# CloudOps – Production-Grade GitOps Deployment Platform Architecture

## 1. High-Level Overview

CloudOps is an automated, security-first application delivery platform built on AWS using **GitOps** principles. Instead of CI pipelines pushing directly into Kubernetes clusters with admin credentials, CI builds, scans, and publishes verified container images to **Amazon ECR**, then updates a declarative **GitOps repository** (`cloudops-gitops`). **ArgoCD**, running inside Kubernetes, continuously watches the GitOps repository and reconciles the cluster to match the approved state in Git.

## 2. End-to-End Delivery Workflow

```mermaid
flowchart LR
    Dev["Developer (VS Code / WSL2)"] -->|"1. PR & Merge to main"| AppRepo["GitHub: cloudops-app"]
    AppRepo -->|"2. Triggers"| CI["GitHub Actions CI"]
    CI -->|"3. Unit Tests, Gitleaks, Trivy FS, SonarQube"| Sec["Quality & Security Gates"]
    Sec -->|"4. Docker Build & Trivy Image Scan"| Img["Verified Container Image"]
    Img -->|"5. Short-lived OIDC Auth (No static keys)"| ECR["Amazon ECR (ap-south-1)"]
    CI -->|"6. Update immutable image tag"| GitOpsRepo["GitHub: cloudops-gitops"]
    GitOpsRepo <-->|"7. Pulls & Reconciles Desired State"| Argo["ArgoCD (Kind / AWS EKS)"]
    Argo -->|"8. Helm Deploy"| AppPods["CloudOps Flask API Pods"]
    AppPods -->|"/metrics"| Prom["Prometheus & Grafana"]
    AppPods -->|"Logs"| CW["AWS CloudWatch Logs"]
    TF["Terraform (v1.17.2) + S3 Native State Lock"] -->|"Provisions"| AWS["AWS VPC, ECR, IAM/OIDC, EKS"]
```

## 3. Repository & Workspace Architecture

To follow real-world GitOps best practices, application code and deployment state are separated into two independent Git repositories inside our local `cloudops-platform` workspace:

```text
devops project 2026/              # Local platform umbrella workspace
|-- cloudops-app/                 # Git Repo #1: Application + CI + Docker + Security config
|   |-- src/
|   |-- tests/
|   |-- .github/workflows/ci.yml
|   |-- security/
|   |-- Dockerfile
|   |-- .dockerignore
|   |-- requirements.txt
|   |-- .gitignore
|   |-- README.md
|
|-- cloudops-gitops/              # Git Repo #2: Declarative Kubernetes & Helm state
|   |-- helm/cloudops-app/
|   |-- environments/dev/
|   |-- argocd/
|   |-- .gitignore
|   |-- README.md
|
|-- terraform/                    # AWS IaC (VPC, ECR, IAM/OIDC, EKS, S3 state bootstrap)
|-- kubernetes/local/             # Kind local cluster configuration
|-- monitoring/                   # Prometheus, Grafana dashboards, Alertmanager rules
|-- scripts/                      # Preflight, setup, verification, and cleanup scripts
|-- docs/                         # Architecture, ADRs, and Phase 0-11 learning notes
|-- .gitignore
|-- Makefile
|-- README.md
```

### Why Separate `cloudops-app` and `cloudops-gitops`?
1. **Prevents infinite CI loops:** Updating a Helm `values.yaml` image tag does not re-trigger the application build pipeline.
2. **Clear security boundary:** Application developers only need write access to `cloudops-app`; deployment approvals and cluster state live in `cloudops-gitops`.
3. **Clean audit trail & rollback:** `git log` in `cloudops-gitops` is a pure history of every production/dev release, and `git revert` cleanly rolls back Kubernetes without touching app code.

## 4. AWS Cloud Architecture (Phase 4 & Phase 8)

- **Region:** `ap-south-1` (Asia Pacific – Mumbai).
- **Networking (VPC):**
  - Custom VPC (`10.0.0.0/16`) spanning 2 Availability Zones (`ap-south-1a`, `ap-south-1b`).
  - **Public Subnets:** Host the temporary NAT Gateway (enabled only during live EKS demos) and an optional ingress/ALB.
  - **Private Subnets:** Host EKS worker nodes so pods and nodes are never directly exposed to the public internet.
- **Container Registry (Amazon ECR):**
  - Private repository with **immutable image tags** (`IMMUTABLE`), scan-on-push enabled, and lifecycle policies to clean up old untagged/excess images.
- **Identity & Access (IAM + GitHub OIDC):**
  - GitHub Actions authenticates to AWS using OpenID Connect (OIDC) short-lived tokens—zero permanent `AWS_ACCESS_KEY_ID` / `AWS_SECRET_ACCESS_KEY` stored in GitHub Secrets.
  - IAM Role trust policy is restricted to `repo:<owner>/cloudops-app:ref:refs/heads/main`.
- **Compute (Amazon EKS – Short-Lived Demo Only):**
  - Managed Kubernetes control plane (`v1.36` or `v1.37` standard support).
  - Minimal managed node group (2× `t3.medium` or `t3.small` depending on monitoring footprint) in private subnets.
- **Terraform Remote State:**
  - S3 bucket with versioning, SSE-S3/KMS encryption, public access blocked, and **S3 native state locking** (`use_lockfile = true` in Terraform `1.17.x`).

## 5. Phased Delivery Plan

| Phase | Focus Area | Environment | Est. AWS Cost |
| :--- | :--- | :--- | :--- |
| **0** | Planning, environment validation & architecture | Local | \$0.00 |
| **1** | Python Flask API (`/`, `/health`, `/metrics`), unit tests, Git workflow | Local | \$0.00 |
| **2** | Non-root minimal Docker containerization & local testing | Local | \$0.00 |
| **3** | GitHub Actions CI (pytest, Gitleaks, Trivy FS, SonarQube) | GitHub | \$0.00 |
| **4** | Terraform VPC, S3 remote state, ECR, EKS modules (plan & gated apply) | AWS (`ap-south-1`) | < \$0.10/mo (S3 + ECR) |
| **5** | GitHub OIDC -> Amazon ECR immutable image push | GitHub + AWS | < \$0.10/mo |
| **6** | Kind local Kubernetes cluster + Helm chart + probes + rollback | Local (Kind) | \$0.00 |
| **7** | ArgoCD GitOps sync, drift detection & Git revert rollback | Local (Kind) | \$0.00 |
| **8** | Short-lived AWS EKS live cloud demonstration & teardown | AWS (`ap-south-1`) | ~\$0.50–\$0.70 for 2 hrs |
| **9** | Prometheus, Grafana dashboards, alerts & CloudWatch logging | Local + AWS | Included in demo |
| **10** | Failure simulation, root-cause diagnosis & recovery time measurement | Kind / EKS | \$0.00 |
| **11** | Portfolio README, diagrams, demo script & interview prep | Local | \$0.00 |
