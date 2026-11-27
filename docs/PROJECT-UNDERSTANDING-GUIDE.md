# CloudOps – Complete Project Understanding & Interview Mastery Guide

> **Who this guide is for:** A fresher / aspiring DevOps or Cloud Engineer who wants to deeply understand **CloudOps – Production-Grade GitOps Deployment Platform on AWS**—not just have code on GitHub, but explain every file, tool, decision, and failure scenario confidently in a real engineering team or technical interview.

---

## Honest Project Status Check (What Is Implemented vs. Planned)

Before learning how the platform works, a real engineer never confuses **files written in a repository** with **systems already running in the cloud**. Here is the exact, verified state of this workspace right now:

| Area | Current Status | What Is Verified in the Repository Today | What Is Still Pending / Not Executed Yet |
| :--- | :--- | :--- | :--- |
| **Flask Application & Tests (`cloudops-app/`)** | **Implemented & Locally Tested** | `src/app.py` (`/`, `/health`, `/ready`, `/metrics`, JSON stdout logs), `tests/test_app.py` (6/6 `pytest` passing), `requirements.txt`, `requirements-dev.txt`, Git repo with feature-branch merge history. | Pushing `cloudops-app` to GitHub (`gh auth login` not completed yet). |
| **Docker Image (`cloudops-app/Dockerfile`)** | **Implemented & Locally Tested** | Hardened non-root `python:3.12-slim` image (`appuser` UID `10001`), OS upgrades, `pip`/`setuptools`/`ensurepip` stripped, `cloudops-api:0.1.0` built, container endpoints tested live, Trivy image scan passed (`0` HIGH/CRITICAL). | Enabling Docker Desktop **WSL integration for Ubuntu** (installed on `D:\Docker`, daemon running on Windows `29.9.3`). |
| **GitHub Actions CI & Security (`cloudops-app/.github/workflows/ci.yml`)** | **Implemented & Locally Scanned** | Full workflow with SHA-pinned actions, `pytest`, `pip check`, Gitleaks, Trivy FS/image, conditional SonarQube (`vars.SONAR_ENABLED`), and gated OIDC ECR + GitOps commit job. Local `gitleaks git` and `trivy fs` passed (`0` issues). | Live execution on GitHub Actions runners; SonarQube server/SonarCloud account setup. |
| **Terraform AWS IaC (`terraform/`)** | **Implemented & Validated Offline** | `bootstrap/main.tf` (S3 + `use_lockfile = true`), `modules/vpc`, `modules/ecr`, `modules/iam-oidc`, `modules/eks`, root stack, `environments/dev/dev.tfvars`. Passed `terraform fmt -check`, `terraform validate`, and `trivy config` (`0` unacknowledged issues). | AWS CLI authentication (`AWS_AUTH=MISSING`), user approval for `terraform apply`, creating the S3 state bucket, VPC, ECR, OIDC role, and EKS cluster. |
| **GitOps Repo & Helm Chart (`cloudops-gitops/`)** | **Implemented & Linted** | Separate Git repo with Helm chart (`helm/cloudops-app/`), `environments/dev/values.yaml`, `environments/eks-dev/values.yaml`, `argocd/project.yaml`, `argocd/application-dev.yaml`. Passed `helm lint` and `trivy config` (`0` issues). | Pushing `cloudops-gitops` to GitHub, creating the Kind cluster (`kubernetes/local/kind-config.yaml`), installing ArgoCD, and testing live sync/drift/rollback. |
| **Monitoring & Alerting (`monitoring/`)** | **Config Files Created** | `monitoring/prometheus/values-kind.yaml`, `monitoring/grafana/cloudops-dashboard.json`, `monitoring/alerts/cloudops-alerts.yaml`. Terraform `modules/eks` defines CloudWatch log groups (`/aws/eks/...`, `/aws/cloudops/...`). | Deploying `kube-prometheus-stack` to Kind/EKS, verifying live dashboards/alerts, and installing a CloudWatch log shipper (e.g. Fluent Bit) during the EKS demo. |
| **Operational Demos & Final Docs** | **Partially Complete** | Local WSL setup script (`scripts/setup.sh`), `verify.sh`, `cleanup-local.sh`, `aws-preflight.sh`, `Makefile`, `docs/architecture.md`, `docs/decisions.md`, `docs/learning-notes/phase-0.md`–`phase-5.md`. | Failure simulation & MTTR recording (Phase 10), root portfolio `README.md`, screenshots, demo video, and Phase 6–11 learning notes. |
| **Alternative / Unused Tools** | **Not Implemented** | — | Jenkins, Docker Compose, Ingress Controller / AWS ALB, External Secrets Operator, Argo Rollouts. |

---

# Layer 1 – Architecture Understanding

## 1. What Problem This Project Solves

When beginners build an application, they usually:
1. Run Python on their laptop (`python app.py`) where it "works on my machine" but breaks on servers.
2. Copy code manually onto a server or run `kubectl apply` from their laptop.
3. Store permanent AWS keys (`AWS_ACCESS_KEY_ID` / `AWS_SECRET_ACCESS_KEY`) in CI tools.
4. Click buttons in the AWS Console to create VPCs, registries, and clusters—then forget what they created and get surprise cloud bills.
5. Have no way to know if the app is slow, crashing, or returning HTTP `500` errors until a user complains.

**CloudOps solves all five problems** by creating an automated, repeatable, security-checked delivery pipeline from a developer's Git commit to a monitored Kubernetes cluster on AWS, using **Infrastructure as Code (Terraform)** and **GitOps (ArgoCD)**.

## 2. Why Companies Need This Type of Platform

Real IT companies deploy code dozens or hundreds of times per day across multiple developers. They need:
- **Speed without chaos:** Every Pull Request automatically runs tests and security scans before code is merged.
- **Reproducibility:** The same Docker container runs identically on a laptop (`Kind`) and in AWS (`EKS`).
- **Auditability & Rollback:** Every infrastructure change is tracked in Terraform, and every Kubernetes deployment change is a Git commit in `cloudops-gitops`, so rolling back a broken release is a single `git revert`.
- **Security & Compliance:** No static AWS credentials sit in GitHub Secrets (thanks to **OIDC**), containers run as non-root users, and vulnerable dependencies or leaked secrets fail the pipeline automatically.
- **Observability:** Metrics (request rate, errors, latency, CPU/memory) and structured JSON logs tell engineers immediately *what* broke and *why*.

## 3. Complete Project Architecture

```mermaid
flowchart LR
    Dev["Developer<br/>(VS Code + Ubuntu WSL2)"] -->|"1. Feature Branch + PR"| AppRepo["GitHub Repo #1<br/>cloudops-app"]
    AppRepo -->|"2. Triggers on PR / Push"| CI["GitHub Actions CI<br/>(SHA-pinned Actions)"]
    CI -->|"3a. Unit Tests"| Tests["pytest + pip check"]
    CI -->|"3b. Security Gates"| Sec["Gitleaks + Trivy FS<br/>(+ optional SonarQube)"]
    Tests --> Build["4. Docker Build &<br/>Trivy Image Scan"]
    Sec --> Build
    Build -->|"5. Push on main via<br/>GitHub OIDC (No static keys)"| ECR["Amazon ECR<br/>(ap-south-1, Immutable Tags)"]
    Build -->|"6. Commit sha-xxxxxxx tag"| GitOpsRepo["GitHub Repo #2<br/>cloudops-gitops"]
    GitOpsRepo <-->|"7. Pull & Reconcile<br/>(Self-Heal + Prune)"| Argo["ArgoCD Controller<br/>(Kind Local / AWS EKS)"]
    Argo -->|"8. Helm Render & Apply"| K8s["Kubernetes Pods<br/>(cloudops-api:8080)"]
    K8s -->|"/metrics scrape"| Prom["Prometheus & Alertmanager"]
    Prom --> Graf["Grafana Dashboards"]
    K8s -->|"JSON stdout logs"| CW["AWS CloudWatch Logs<br/>(EKS Phase 8/9)"]
    TF["Terraform v1.17.2<br/>+ S3 Native Lock (.tflock)"] -->|"Provisions Separately"| AWS["AWS VPC, Subnets, SGs,<br/>ECR, IAM OIDC, EKS"]
```

### Why There Are Two Separate Git Repositories
- **`cloudops-app` (Application Repo):** Owns Python Flask source code (`src/`), unit tests (`tests/`), `Dockerfile`, and CI (`.github/workflows/ci.yml`).
- **`cloudops-gitops` (Deployment State Repo):** Owns the Helm chart (`helm/cloudops-app/`), environment overrides (`environments/dev/`, `environments/eks-dev/`), and ArgoCD manifests (`argocd/`).

If both lived in one repo, committing a new image tag in `values.yaml` could re-trigger the application build pipeline in an infinite loop, and every developer who can edit Python code could also alter production cluster settings.

## 4. End-to-End Code Travel: From GitHub to Kubernetes

1. **Code & Branching:** Developer creates a feature branch in `cloudops-app`, modifies `src/app.py` and `tests/test_app.py`, and opens a Pull Request against `main`.
2. **Pull Request CI Gate:** GitHub Actions starts `test` (`pip check`, `pytest -v`) and `security-scan` (`gitleaks`, `trivy fs`) in parallel. If both pass, `docker-build-and-scan` builds the container and scans it with Trivy (`HIGH,CRITICAL`). Nothing is pushed to AWS on a PR.
3. **Merge to `main`:** Once approved and merged, CI runs again on `main`.
4. **OIDC & ECR Publish (when `vars.AWS_ECR_ENABLED == 'true'`):** The `publish-ecr-and-gitops` job requests a short-lived GitHub OIDC token, exchanges it with AWS IAM (`sts:AssumeRoleWithWebIdentity`) for temporary credentials, builds an image tagged `sha-<7-char-commit>`, and pushes it to Amazon ECR.
5. **GitOps Tag Update (when `vars.GITOPS_SYNC_ENABLED == 'true'`):** CI checks out `cloudops-gitops`, updates `image.tag` in `environments/eks-dev/values.yaml`, and commits + pushes to `cloudops-gitops`.
6. **ArgoCD Reconciliation (Pull Model):** ArgoCD (running inside Kind or EKS) detects the new commit in `cloudops-gitops`, renders the Helm chart with the environment values, sees `OutOfSync`, and updates the Kubernetes `Deployment` via rolling update.
7. **Health Probes & Traffic Shift:** Kubernetes starts the new pod, checks `/ready` and `/health`, and routes Service traffic only after `/ready` returns HTTP `200`.
8. **Observability:** Prometheus scrapes `/metrics` every 15s (configured in `monitoring/prometheus/values-kind.yaml`), Grafana visualizes request rate/errors/latency, and in EKS, CloudWatch receives control-plane and container logs.

## 5. What Happens at Every Stage & What Happens When a Stage Fails

| Stage | Normal Behavior | What Happens If It Fails |
| :--- | :--- | :--- |
| **1. `test` job (`pytest`)** | Installs `requirements-dev.txt`, checks dependency consistency (`pip check`), runs 6 unit tests. | Job exits non-zero. `docker-build-and-scan` (`needs: [test, security-scan]`) is **skipped**; PR cannot be merged cleanly. |
| **2. `security-scan` job** | Gitleaks checks Git history for secrets; Trivy scans dependencies/Dockerfile for `HIGH,CRITICAL` issues. | Pipeline fails immediately (`exit-code: "1"`). Leaked secrets or vulnerable libraries never reach a Docker build. |
| **3. `docker-build-and-scan`** | Builds `cloudops-api` image and scans OS + Python packages inside it with Trivy. | Pipeline fails before `publish-ecr-and-gitops`. Unpatched image is **never pushed to ECR**. |
| **4. `publish-ecr-and-gitops`** | Uses GitHub OIDC -> temporary AWS role -> pushes immutable `sha-<7>` tag -> commits tag to `cloudops-gitops`. | If OIDC role trust fails or ECR tag already exists (`IMMUTABLE`), push fails; `cloudops-gitops` is untouched, so **production keeps running the previous healthy version**. |
| **5. ArgoCD Sync** | Compares Git (`cloudops-gitops`) vs live cluster; applies Helm manifests (`selfHeal: true`, `prune: true`). | ArgoCD marks app `Degraded` or `OutOfSync` and stops progression. Old healthy pods remain active if `readinessProbe` on new pods fails! |
| **6. Kubernetes Pod Runtime** | Runs 2 replicas as UID `10001` with `readOnlyRootFilesystem: true`, checking `/ready` and `/health`. | If `/ready` returns `503`, Service stops sending traffic to that pod. If `/health` fails 3 times, kubelet restarts the container (`CrashLoopBackOff` if repeated). |

## 6. Real-World Company Example

Imagine a fintech startup running a payment-status microservice:
- An engineer fixes a bug in a Python endpoint on `feature/fix-timeout` and opens a PR.
- CI blocks the PR because they accidentally left a test API token in a config file (caught by **Gitleaks**). They remove the key and clean the commit; CI passes.
- After merging to `main`, CI builds `sha-9f3a12b`, verifies Trivy reports `0` critical/high CVEs, pushes it to ECR via OIDC, and updates `cloudops-gitops`.
- **ArgoCD** rolls out `sha-9f3a12b` on EKS. Within 60 seconds, **Grafana** shows HTTP `500` errors spiking (`CloudOpsHighErrorRate` alert fires).
- The on-call engineer runs `git revert` in `cloudops-gitops` and pushes—ArgoCD automatically restores the previous healthy tag in under a minute without anyone running manual `kubectl edit` commands.

> **Layer 1 Self-Test:** Can you take a blank sheet of paper, draw the two repos (`cloudops-app` and `cloudops-gitops`), trace how code moves from a PR to ECR to ArgoCD to Kubernetes pods, and explain where Terraform sits?

---

# Layer 2 – Tool Understanding

For every technology used in this repository, here is what it does, why we need it, and how it fits together.

## 1. Git and GitHub
1. **What is it?** Git is a distributed version control system tracking every file change; GitHub is the cloud platform hosting Git repositories, Pull Requests, and CI workflows.
2. **Why do we need it?** Without Git, teams overwrite each other's code and cannot roll back mistakes. In GitOps, Git is also the **single source of truth** for Kubernetes deployments.
3. **What problem does it solve?** Tracks code history, enables safe parallel work on feature branches, and enforces review gates via Pull Requests.
4. **How does it work?** Commits store snapshots of files; branches (`feature/...`) isolate changes until merged into `main`.
5. **Where is it used in this project?** Two separate local Git repositories exist today: `cloudops-app/` (5 commits with feature-branch merges) and `cloudops-gitops/` (1 initial commit).
6. **How does it communicate with other tools?** Pushes to GitHub trigger **GitHub Actions**; **ArgoCD** polls `cloudops-gitops` over HTTPS to detect new deployment commits.
7. **What happens if we do not use it?** No code history, no automated CI trigger, no Pull Request checks, and no GitOps rollback (`git revert`).
8. **Alternatives:** GitLab, Bitbucket, Azure Repos, Gitea.
9. **Pros & Cons:** (+) Industry standard, free public/private repos, native GitHub Actions & OIDC; (–) Merge conflicts require manual resolution; Git history retains secrets unless scrubbed or blocked early.

## 2. GitHub Actions *(CI Pipeline — Alternative: Jenkins)*
1. **What is it?** GitHub's built-in CI/CD automation engine defined in YAML inside `.github/workflows/`.
2. **Why do we need it?** Automates testing, secret/vulnerability scanning, Docker image builds, and ECR pushes on every PR and merge.
3. **What problem does it solve?** Eliminates slow, error-prone manual builds and prevents untested or insecure code from reaching `main`.
4. **How does it work?** GitHub listens for `pull_request` / `push` events on `main`, spins up fresh `ubuntu-latest` VMs, and executes jobs (`test`, `security-scan`, `docker-build-and-scan`, `publish-ecr-and-gitops`).
5. **Where is it used in this project?** `cloudops-app/.github/workflows/ci.yml` (implemented and SHA-pinned; awaiting repo push to run on GitHub runners).
6. **How does it communicate with other tools?** Runs `pytest`, `gitleaks-action`, `trivy-action`, `SonarSource/sonarqube-scan-action`, Docker Buildx, AWS STS (OIDC), Amazon ECR, and pushes commits to `cloudops-gitops`.
7. **What happens if we do not use it?** Engineers must manually run tests, Trivy scans, and `docker push` from laptops—humans forget steps.
8. **Alternatives:** **Jenkins** (self-hosted), GitLab CI, CircleCI, AWS CodeBuild. *(Jenkins is NOT implemented in this project; GitHub Actions replaced it to avoid maintaining a 24/7 EC2 Jenkins server.)*
9. **Pros & Cons:** (+) Zero server maintenance, native GitHub OIDC, clean YAML; (–) Tied to GitHub; free tier has monthly runner minute limits on private repos.

## 3. Docker *(Local Containerization — Docker Compose Not Used)*
1. **What is it?** A platform that packages an application and its runtime dependencies into an isolated, portable container image.
2. **Why do we need it?** Ensures Flask `3.1.3`, Gunicorn `27.0.1`, and Python `3.12` behave identically everywhere.
3. **What problem does it solve?** Eliminates *"it worked on my laptop"* mismatches (e.g., Gunicorn cannot even run natively on Windows because of Unix `fcntl`, whereas it runs cleanly inside our Linux container!).
4. **How does it work?** `Dockerfile` builds layered filesystem snapshots (`cloudops-api:0.1.0`), and the container runtime isolates CPU, filesystem, and ports (`8080`).
5. **Where is it used in this project?** `cloudops-app/Dockerfile` and `.dockerignore`. Image `cloudops-api:0.1.0` was built and tested on Docker Desktop `29.9.3`. *(Note: Docker Compose is NOT present because this is a single API container and multi-service orchestration is handled by Kind/Kubernetes.)*
6. **How does it communicate with other tools?** Built by GitHub Actions, scanned by **Trivy**, pushed to **Amazon ECR**, and pulled by **Kind / EKS** pods.
7. **What happens if we do not use it?** Kubernetes cannot schedule your app, and you would have to manually configure Python/Gunicorn on EC2 hosts.
8. **Alternatives:** Podman, Buildah, Kaniko (for building images inside Kubernetes).
9. **Pros & Cons:** (+) Portable, fast, standard OCI images; (–) Images can bloat or contain CVEs if base images aren't patched and scanned.

## 4. Amazon ECR (Elastic Container Registry)
1. **What is it?** AWS's managed private Docker container registry.
2. **Why do we need it?** Kubernetes nodes (especially EKS) need a secure, central registry inside AWS to pull container images without hitting Docker Hub rate limits.
3. **What problem does it solve?** Stores versioned, encrypted, immutable Docker images privately inside your AWS account (`ap-south-1`).
4. **How does it work?** Terraform creates the repository with `IMMUTABLE` tags and `scan_on_push = true`; CI logs in via short-lived OIDC credentials and runs `docker push`.
5. **Where is it used in this project?** `terraform/modules/ecr/main.tf` and `cloudops-app/.github/workflows/ci.yml` (`publish-ecr-and-gitops` job) + `cloudops-gitops/environments/eks-dev/values.yaml`. *(Not yet provisioned in AWS—validated offline in Terraform.)*
6. **How does it communicate with other tools?** Receives images from GitHub Actions via `aws-actions/amazon-ecr-login`; EKS worker nodes pull images via `AmazonEC2ContainerRegistryReadOnly` IAM policy.
7. **What happens if we do not use it?** You would have to push private images to Docker Hub or GitHub Container Registry (GHCR) and manage external registry pull secrets inside Kubernetes.
8. **Alternatives:** GitHub Container Registry (GHCR), Docker Hub, JFrog Artifactory, Harbor.
9. **Pros & Cons:** (+) Native IAM integration with EKS, private over AWS network, very cheap (`$0.10/GB/month`); (–) AWS-specific.

## 5. Terraform (`v1.17.2`)
1. **What is it?** HashiCorp's declarative Infrastructure as Code (IaC) tool that creates, updates, and destroys cloud infrastructure from `.tf` files.
2. **Why do we need it?** Provisioning a VPC, subnets, route tables, IAM OIDC roles, ECR, and EKS manually takes dozens of error-prone AWS Console clicks.
3. **What problem does it solve?** Makes infrastructure repeatable, version-controlled, reviewable (`terraform plan`), and safely tear-downable (`terraform destroy`) to prevent surprise AWS bills.
4. **How does it work?** Compares `.tf` files against its recorded **state file** (`terraform.tfstate` stored in S3 with native `.tflock` locking) and calls AWS APIs to reconcile differences.
5. **Where is it used in this project?** `terraform/bootstrap/`, `terraform/modules/{vpc,ecr,iam-oidc,eks}`, and root `terraform/*.tf`. *(Formatted and validated offline with Terraform `1.17.2`; not yet applied to AWS.)*
6. **How does it communicate with other tools?** Calls AWS APIs via `hashicorp/aws` (`v6.74.0`) and `hashicorp/tls` (`v4.4.2`); outputs (`ecr_repository_url`, `github_actions_role_arn`, `eks_cluster_name`) feed GitHub Actions and `kubectl`.
7. **What happens if we do not use it?** Manual AWS Console clicks lead to configuration drift, missing tags, security misconfigurations, and forgotten NAT Gateways/clusters costing hundreds of dollars.
8. **Alternatives:** AWS CloudFormation, AWS CDK, Pulumi, OpenTofu.
9. **Pros & Cons:** (+) Multi-cloud, modular, `plan` preview before changes, native S3 locking in `1.17.x`; (–) State files must be protected carefully and never committed to Git.

## 6. AWS IAM (with GitHub OIDC) & VPC Networking
1. **What are they?** **IAM** controls *who can do what* in AWS; **VPC** is your private isolated cloud network (public/private subnets, route tables, IGW, NAT Gateway, Security Groups).
2. **Why do we need them?** Security and network isolation: CI needs permission *only* to push to one ECR repo, and EKS worker nodes shouldn't sit exposed on public IPs.
3. **What problem do they solve?** Prevents leaked permanent AWS keys (via GitHub OIDC) and blocks unauthorized internet traffic to worker nodes (via private subnets & restricted Security Groups).
4. **How do they work?**
   - **OIDC:** GitHub issues a short-lived signed JWT; `terraform/modules/iam-oidc` trusts *only* `repo:<owner>/cloudops-app:ref:refs/heads/main`.
   - **VPC:** `10.0.0.0/16` split across 2 AZs with public subnets (for optional NAT Gateway), private subnets (for EKS nodes), free S3 Gateway Endpoint, and Security Group allowing only port `8080` from inside the VPC.
5. **Where are they used in this project?** `terraform/modules/iam-oidc/` and `terraform/modules/vpc/`.
6. **How do they communicate with other tools?** GitHub Actions assumes the OIDC IAM role; EKS places worker nodes and ENIs inside the VPC private subnets.
7. **What happens if we do not use them?** Using AWS root keys or `AdministratorAccess` static keys risks total account compromise; placing nodes in public subnets exposes them to internet port scans.
8. **Alternatives:** Static IAM User keys (insecure), AWS Secrets Manager / IAM Identity Center for humans, default VPC (too permissive).
9. **Pros & Cons:** (+) Zero static CI credentials, fine-grained blast-radius control; (–) IAM policies and VPC routing/NAT Gateways require careful debugging when misconfigured.

## 7. Kubernetes, Kind (`v0.33.0`), Helm (`v4.3.2`), & AWS EKS (`1.36`)
1. **What are they?**
   - **Kubernetes:** Container orchestration engine that schedules pods, restarts crashed containers, performs health checks, and routes traffic via Services.
   - **Kind:** Runs a full Kubernetes cluster locally inside Docker containers for \$0.00.
   - **AWS EKS:** AWS-managed Kubernetes control plane (`$0.10/hr`) paired with EC2 worker nodes.
   - **Helm:** Kubernetes package manager that templates YAML manifests using `values.yaml` per environment.
2. **Why do we need them?** Running raw `docker run` on one VM has no auto-healing, rolling updates, or multi-node scaling; Helm avoids copy-pasting YAML for `dev` vs `eks-dev`.
3. **What problem do they solve?** Automated pod recovery, zero-downtime rolling deployments, resource limits, and reusable multi-environment configuration.
4. **How do they work?** Helm renders templates (`deployment.yaml`, `service.yaml`, `serviceaccount.yaml`) + environment values (`environments/dev/values.yaml`) -> Kubernetes API schedules pods (`2` replicas) -> kubelet monitors `/health` and `/ready`.
5. **Where are they used in this project?** `kubernetes/local/kind-config.yaml`, `cloudops-gitops/helm/cloudops-app/`, `cloudops-gitops/environments/{dev,eks-dev}/`, and `terraform/modules/eks/`. *(Helm chart linted & Trivy-scanned; Kind & EKS runtime deployments pending.)*
6. **How do they communicate with other tools?** ArgoCD applies the Helm chart into Kind/EKS; Kind/EKS nodes pull images from local Docker (Kind) or ECR (EKS); Prometheus scrapes pod `/metrics`.
7. **What happens if we do not use them?** Manual SSH deployments with no automatic pod restart or rolling zero-downtime updates; without Kind, every Kubernetes test would cost EKS hourly fees.
8. **Alternatives:** Kustomize (instead of Helm), Minikube / k3d (instead of Kind), AWS ECS / Fargate (instead of EKS).
9. **Pros & Cons:** (+) Industry-standard cloud-native orchestration, Kind saves money locally, Helm supports clean upgrades/rollbacks; (–) Steep learning curve and EKS carries hourly control-plane cost.

## 8. ArgoCD (`v3.6.3` Target)
1. **What is it?** A declarative GitOps continuous delivery controller running *inside* Kubernetes.
2. **Why do we need it?** Keeps CI out of your Kubernetes cluster (CI never holds kubeconfig/cluster-admin credentials!) and automatically fixes manual cluster drift.
3. **What problem does it solve?** Eliminates snowflake environments where someone ran `kubectl edit` manually and broke production, and makes rollbacks as simple as `git revert`.
4. **How does it work?** Watches `cloudops-gitops` (`argocd/application-dev.yaml`), renders the Helm chart, compares Git state vs live Kubernetes state, and auto-syncs (`selfHeal: true`, `prune: true`).
5. **Where is it used in this project?** `cloudops-gitops/argocd/project.yaml` and `cloudops-gitops/argocd/application-dev.yaml`. *(Manifests written; live ArgoCD install on Kind/EKS pending.)*
6. **How does it communicate with other tools?** Pulls `cloudops-gitops` over HTTPS -> calls the Kubernetes API inside the cluster to reconcile Helm resources.
7. **What happens if we do not use it?** CI must push directly to EKS (requiring cluster credentials inside GitHub Actions), and manual cluster changes go unnoticed.
8. **Alternatives:** Flux CD, push-based `helm upgrade` in GitHub Actions.
9. **Pros & Cons:** (+) Strong security (pull model), visual UI, automatic drift self-healing; (–) Adds controller memory overhead on small clusters.

## 9. Prometheus, Alertmanager & Grafana
1. **What are they?** **Prometheus** scrapes and stores time-series metrics; **Alertmanager** fires alerts when rules breach thresholds; **Grafana** renders visual dashboards.
2. **Why do we need them?** Passing `/health` doesn't tell you if latency jumped 10x or 4xx/5xx errors spiked.
3. **What problem does it solve?** Gives real-time visibility into request rate, error rate, p95 latency, pod availability, CPU, memory, and container restarts.
4. **How does it work?** Flask exposes `/metrics` via `prometheus_client`. Pod annotations (`prometheus.io/scrape: "true"`) tell Prometheus (`values-kind.yaml`) to scrape port `8080` every 15s; `cloudops-alerts.yaml` evaluates PromQL alert rules; Grafana queries Prometheus (`cloudops-dashboard.json`).
5. **Where is it used in this project?** `cloudops-app/src/app.py` (`/metrics` tested), `cloudops-gitops/helm/cloudops-app/values.yaml` (pod annotations), and `monitoring/{prometheus,grafana,alerts}/` *(configs created; live stack deployment pending)*.
6. **How does it communicate with other tools?** Prometheus scrapes Flask pods over HTTP (`:8080/metrics`) and Kubernetes cAdvisor/kube-state-metrics; Grafana queries Prometheus via PromQL.
7. **What happens if we do not use it?** Blind deployments—you cannot measure SLA latency, error spikes, or memory leaks before OOM crashes.
8. **Alternatives:** AWS Managed Prometheus/Grafana (expensive for learners), Datadog, New Relic, CloudWatch Container Insights metrics.
9. **Pros & Cons:** (+) Free open-source standard, rich PromQL, reusable across Kind and EKS; (–) Consumes cluster RAM/CPU (tuned down in `values-kind.yaml` for small nodes).

## 10. AWS CloudWatch Logs
1. **What is it?** AWS's managed log aggregation and monitoring service.
2. **Why do we need it?** EKS worker nodes and pods are ephemeral—when a pod dies, its local logs vanish unless shipped centrally.
3. **What problem does it solve?** Stores EKS API/audit/authenticator logs and application JSON logs in searchable CloudWatch Log Groups with controlled retention.
4. **How does it work?** `terraform/modules/eks/main.tf` enables `enabled_cluster_log_types = ["api", "audit", "authenticator"]`, creates log groups with `retention_in_days = 7`, and attaches `CloudWatchAgentServerPolicy` to worker nodes. Our Flask app outputs JSON logs to `stdout` ready for CloudWatch agent/Fluent Bit pickup.
5. **Where is it used in this project?** `cloudops-app/src/app.py` (JSON logging verified in `docker logs`) and `terraform/modules/eks/main.tf` *(Terraform validated; live EKS log shipping pending Phase 8/9)*.
6. **How does it communicate with other tools?** EKS control plane writes directly to `/aws/eks/<cluster>/cluster`; Fluent Bit / CloudWatch agent (to be deployed in EKS demo) ships pod `stdout` logs to CloudWatch.
7. **What happens if we do not use it?** Debugging why an EKS pod crashed 20 minutes ago or who accessed the API server becomes nearly impossible.
8. **Alternatives:** Loki + Promtail (great open-source Grafana stack), ELK/OpenSearch, Datadog Logs.
9. **Pros & Cons:** (+) Native to EKS, zero log server maintenance, 7-day retention controls cost; (–) Ingestion costs add up at huge log volumes.

## 11. Trivy (`v0.76.2`), Gitleaks (`v8.30.1`), & SonarQube
1. **What are they?**
   - **Trivy:** All-in-one scanner for OS/Python CVEs, Dockerfiles, Terraform, and Kubernetes YAML misconfigurations.
   - **Gitleaks:** Scans Git commits and files for hardcoded secrets/API keys.
   - **SonarQube:** Static code-quality analyzer (bugs, code smells, test coverage).
2. **Why do we need them?** Catch security vulnerabilities, misconfigured security groups, and accidental secret commits *before* deployment.
3. **What problem do they solve?** Prevents supply-chain CVEs, public S3/EKS exposures, and leaked credentials in Git history.
4. **How do they work?** Run locally via `scripts/verify.sh` and automatically in GitHub Actions (`security-scan`, `docker-build-and-scan`, and conditional `sonarqube`).
5. **Where are they used in this project?** Installed in WSL2 (`scripts/setup.sh`), configured in `cloudops-app/trivy.yaml`, `security/trivy/trivy.yaml`, `sonar-project.properties`, and `.github/workflows/ci.yml`. *(Gitleaks and Trivy actively tested locally; SonarQube is wired conditionally via `vars.SONAR_ENABLED == 'true'`.)*
6. **How do they communicate with other tools?** Exit with code `1` on `HIGH`/`CRITICAL` issues or leaked secrets, blocking GitHub Actions from building or pushing images.
7. **What happens if we do not use them?** Vulnerable base images (`libzstd1`, `setuptools`), insecure `0.0.0.0/0` rules, or secrets could reach production unnoticed.
8. **Alternatives:** Snyk, Grype, Checkov/tfsec (IaC), TruffleHog (secrets).
9. **Pros & Cons:** (+) Free, fast, single binary (`trivy`) covers code + Docker + Terraform + K8s; (–) Can report false positives or vendored SBOM warnings (like the `pip` SBOM we diagnosed!) that require engineering analysis.

> **Layer 2 Self-Test:** Without looking back, explain in one sentence each why this project needs **Docker**, **Terraform**, **GitHub OIDC**, **Helm**, and **ArgoCD**.

---

# Layer 3 – Implementation Understanding

## 1. Actual Repository Folder Structure

Instead of putting application code and Kubernetes manifests inside one confusing Git monorepo, this workspace holds **two independent Git repositories** (`cloudops-app/` and `cloudops-gitops/`) alongside shared infrastructure, local Kubernetes, monitoring, security, scripts, and learning docs:

```text
devops project 2026/
|-- .gitignore                               # Root ignore rules (.env, *.tfstate, kubeconfig, .venv)
|-- Makefile                                 # Shortcut targets (setup, verify, helm-lint, kind-up, kind-down)
|-- cloudops-app/                            # GIT REPO #1 (Application + Docker + CI)
|   |-- .github/
|   |   |-- PULL_REQUEST_TEMPLATE.md         # PR checklist for contributors
|   |   |-- workflows/ci.yml                 # SHA-pinned GitHub Actions CI + OIDC ECR publish
|   |-- .dockerignore                        # Excludes .git, .venv, tests, secrets from Docker build
|   |-- .gitignore                           # App-level ignore rules
|   |-- Dockerfile                           # Hardened non-root Python 3.12-slim + Gunicorn container
|   |-- README.md                            # App local dev, endpoints, and Git workflow guide
|   |-- requirements.txt                     # Runtime-only pinned deps (Flask, gunicorn, prometheus-client)
|   |-- requirements-dev.txt                 # Dev/test deps (-r requirements.txt + pytest)
|   |-- sonar-project.properties             # SonarQube/SonarCloud project metadata
|   |-- trivy.yaml                           # Trivy severity and skip-dir settings
|   |-- src/
|   |   |-- __init__.py
|   |   |-- app.py                           # Flask app factory, JSON logs, /health, /ready, /metrics
|   |-- tests/
|       |-- __init__.py
|       |-- test_app.py                      # 6 pytest unit tests
|-- cloudops-gitops/                         # GIT REPO #2 (Declarative K8s / Helm / ArgoCD)
|   |-- .gitignore
|   |-- README.md
|   |-- argocd/
|   |   |-- project.yaml                     # ArgoCD AppProject restricting namespace & resource kinds
|   |   |-- application-dev.yaml             # ArgoCD Application syncing helm/cloudops-app with dev values
|   |-- environments/
|   |   |-- dev/values.yaml                  # Kind local values (NodePort 30080, cloudops-api:0.1.0)
|   |   |-- eks-dev/values.yaml              # AWS EKS demo values (ClusterIP, ECR repository placeholder)
|   |-- helm/cloudops-app/
|       |-- Chart.yaml
|       |-- values.yaml                      # Secure defaults (UID 10001, readOnlyRootFilesystem, probes)
|       |-- templates/
|           |-- _helpers.tpl                 # Reusable Helm name and label helpers
|           |-- deployment.yaml              # Pod securityContext, probes, limits, emptyDir mounts
|           |-- service.yaml                 # ClusterIP or NodePort Service
|           |-- serviceaccount.yaml          # Least-privilege ServiceAccount (no automount token)
|-- kubernetes/local/kind-config.yaml        # Kind 2-node local cluster exposing ports 8080 & 30300
|-- monitoring/
|   |-- alerts/cloudops-alerts.yaml          # PrometheusRule alerts (5xx, p95 latency, pod down, restarts)
|   |-- grafana/cloudops-dashboard.json      # 7-panel Grafana dashboard JSON
|   |-- prometheus/values-kind.yaml          # Lightweight kube-prometheus-stack Helm values
|-- scripts/
|   |-- setup.sh                             # SHA-256 verified WSL2 installer for 8 DevOps CLIs
|   |-- verify.sh                            # Runs Gitleaks, Trivy, Terraform validate, and Helm lint
|   |-- aws-preflight.sh                     # Checks AWS CLI auth (non-root) and region without printing keys
|   |-- cleanup-local.sh                     # Safely deletes Kind cluster without touching AWS
|-- security/
|   |-- sonar/sonar-project.properties       # Reference copy of SonarQube config
|   |-- trivy/trivy.yaml                     # Reference copy of Trivy policy
|-- terraform/
|   |-- versions.tf                          # Pins Terraform ~> 1.17.0, AWS ~> 6.0, TLS ~> 4.0
|   |-- providers.tf                         # AWS provider with default cost/owner tags
|   |-- variables.tf                         # Input variables (enable_eks & enable_nat_gateway default false)
|   |-- main.tf                              # Composes vpc, ecr, github_oidc, and gated eks module
|   |-- outputs.tf                           # Exports vpc_id, ecr_repository_url, github_actions_role_arn, eks
|   |-- backend.tf.example                   # S3 backend template using native use_lockfile = true
|   |-- bootstrap/
|   |   |-- main.tf                          # Standalone S3 state bucket (versioned, encrypted, prevent_destroy)
|   |   |-- terraform.tfvars.example
|   |-- environments/dev/
|   |   |-- dev.tfvars                       # Safe dev defaults (ap-south-1, enable_eks = false)
|   |   |-- backend.hcl.example
|   |-- modules/{vpc,ecr,iam-oidc,eks}/      # Reusable Terraform infrastructure modules
|-- docs/
    |-- architecture.md
    |-- decisions.md
    |-- learning-notes/phase-0.md .. phase-5.md
    |-- PROJECT-UNDERSTANDING-GUIDE.md       # This guide
```

> **Note on Docker Compose:** There is **no `docker-compose.yml`** in this project. Local single-container runs use `docker run`, and multi-component Kubernetes testing uses **Kind** (`kubernetes/local/kind-config.yaml`).

---

## 2. File-by-File Deep Dive

### A. Application Source Code (`cloudops-app/src/app.py` & `cloudops-app/tests/test_app.py`)

1. **What is this file?** `src/app.py` is the Python Flask microservice API; `tests/test_app.py` holds its 6 automated unit tests.
2. **Why did we create it?** To provide a realistic service with health checks, readiness checks, structured logs, and Prometheus metrics so our CI, Docker, Kubernetes, ArgoCD, and Monitoring layers have a real workload to deploy and observe.
3. **Line-by-line code walkthrough (`src/app.py`):**

```python
# Lines 41-62: Application factory + isolated Prometheus registry
def create_app(test_config: dict[str, Any] | None = None) -> Flask:
    app = Flask(__name__)
    app.config["APP_NAME"] = os.getenv("APP_NAME", "cloudops-api")
    app.config["APP_VERSION"] = os.getenv("APP_VERSION", "0.1.0")
    app.config["ENVIRONMENT"] = os.getenv("ENVIRONMENT", "local")
    app.config["APP_HEALTHY"] = _is_truthy(os.getenv("APP_HEALTHY"), default=True)
    ...
    registry = CollectorRegistry()
```
- **Why `create_app()`?** Tests can instantiate separate healthy and unhealthy apps (`APP_HEALTHY=False`) without sharing global state.
- **Why `CollectorRegistry()` per app?** Without a per-app registry, calling `create_app()` twice in `pytest` throws `Duplicated timeseries in CollectorRegistry`.

```python
# Lines 83-116: Request timing, Prometheus metrics, and JSON stdout logging
@app.before_request
def start_timer() -> None:
    g.request_start_time = time.perf_counter()

@app.after_request
def record_metrics_and_log(response: Response) -> Response:
    endpoint = request.url_rule.rule if request.url_rule else "unknown"
    if endpoint != "/metrics":
        elapsed = time.perf_counter() - getattr(g, "request_start_time", time.perf_counter())
        request_counter.labels(method=request.method, endpoint=endpoint, status=str(response.status_code)).inc()
        request_latency.labels(method=request.method, endpoint=endpoint).observe(elapsed)
        ...
        logger.info(json.dumps(log_record))
    return response
```
- `start_timer()` stores the request start timestamp in Flask's per-request `g` object.
- `record_metrics_and_log()` excludes `/metrics` scrapes from inflating user traffic counters, updates `http_requests_total` and `http_request_duration_seconds`, and writes one JSON line to `stdout` (`timestamp`, `level`, `service`, `environment`, `method`, `path`, `status`, `duration_ms`).

```python
# Lines 135-175: Health, Readiness, and Metrics routes
@app.get("/health") ... # Returns 200 {"status": "healthy"} or 503 if APP_HEALTHY is false
@app.get("/ready")  ... # Returns 200 {"status": "ready"} or 503 if APP_HEALTHY is false
@app.get("/metrics") ... # Returns Prometheus exposition text via generate_latest(registry)
```
4. **Connections:** `requirements.txt` pins `Flask==3.1.3`, `gunicorn==27.0.1`, `prometheus-client==0.26.0`. `Dockerfile` launches `src.app:app` via Gunicorn. `deployment.yaml` probes `/health` and `/ready` and annotates `/metrics` for Prometheus.
5. **If changed/removed:** Removing `/health` or `/ready` causes Kubernetes probes to fail with `404` and restart/unroute pods. Removing `/metrics` breaks Prometheus scraping and Grafana panels.
6. **How to test:**
   ```bash
   cd cloudops-app
   pytest -v
   python -m src.app   # Then curl http://127.0.0.1:5000/health and /metrics
   ```

---

### B. Containerization (`cloudops-app/Dockerfile` & `.dockerignore`)

1. **What are these files?** `Dockerfile` builds the OCI container image; `.dockerignore` blocks local files from the Docker build context.
2. **Why did we create them?** To package Python `3.12` + Gunicorn securely as a non-root user and eliminate base-image CVEs.
3. **Line-by-line code walkthrough (`Dockerfile`):**

```dockerfile
FROM python:3.12-slim                          # Line 5: Compact official Debian-based Python 3.12 image
ENV PYTHONDONTWRITEBYTECODE=1 \                # Line 8-13: No .pyc clutter, unbuffered logs, default env vars
    PYTHONUNBUFFERED=1 \
    PORT="8080"
WORKDIR /app                                   # Line 15
RUN apt-get update \                           # Lines 18-20: Patches OS CVEs (e.g., libzstd1 CVE-2026-124851)
    && apt-get upgrade -y --no-install-recommends \
    && rm -rf /var/lib/apt/lists/*
RUN groupadd --gid 10001 appgroup \            # Lines 23-24: Non-root user/group (UID/GID 10001)
    && useradd --uid 10001 --gid appgroup --shell /usr/sbin/nologin --create-home appuser
COPY requirements.txt .                        # Lines 28-31: Install deps, then strip pip/setuptools/ensurepip
RUN pip install --no-cache-dir -r requirements.txt \
    && python -m pip uninstall -y pip setuptools \
    && rm -rf /usr/local/lib/python3.12/ensurepip
COPY --chown=10001:10001 src/ ./src/           # Line 34: Only copy app code owned by appuser
USER 10001:10001                               # Line 37: Drop root privileges
EXPOSE 8080                                    # Line 40: Unprivileged port > 1024
HEALTHCHECK --interval=30s --timeout=3s --start-period=10s --retries=3 \
    CMD python -c "import urllib.request; urllib.request.urlopen('http://127.0.0.1:8080/health', timeout=2)" || exit 1
CMD ["gunicorn", "--bind", "0.0.0.0:8080", "--workers", "2", "--threads", "4", "--access-logfile", "-", "--error-logfile", "-", "src.app:app"]
```
- **Why uninstall `pip`, `setuptools`, and `ensurepip`?** During our real Phase 2 Trivy scan, `pip`'s bundled CycloneDX SBOM (`pip/_vendor/bom.cdx.json`) and `ensurepip` triggered `CVE-2025-47273` (`setuptools 70.3.0`). Stripping them removed the CVE **and** hardened the runtime container so no package manager remains inside production pods.
4. **Connections:** `.dockerignore` prevents `.git/`, `.venv/`, `tests/`, and `.env` from entering the image. `deployment.yaml` sets `runAsUser: 10001` matching `USER 10001:10001` and mounts `emptyDir` at `/home/appuser/.gunicorn` because Gunicorn writes its control socket there.
5. **If changed/removed:** Removing `USER 10001:10001` breaks Kubernetes deployment because `runAsNonRoot: true` in Helm rejects root images with `CreateContainerConfigError`. Changing port `8080` without updating `values.yaml` (`targetPort: 8080`) breaks Service traffic and probes.
6. **How to test:**
   ```bash
   docker build -t cloudops-api:0.1.0 ./cloudops-app
   docker run -d --name test-api -p 18080:8080 cloudops-api:0.1.0
   docker exec test-api id                      # Should show uid=10001(appuser)
   curl http://127.0.0.1:18080/health
   trivy image --severity HIGH,CRITICAL --ignore-unfixed cloudops-api:0.1.0
   docker rm -f test-api
   ```

---

### C. GitHub Actions CI & Security Configs (`cloudops-app/.github/workflows/ci.yml`, `trivy.yaml`, `sonar-project.properties`)

1. **What are these files?** `ci.yml` defines the 5-job automated CI/CD pipeline; `trivy.yaml` configures Trivy severities and excluded directories; `sonar-project.properties` configures SonarQube source/test paths.
2. **Why did we create them?** To automatically block broken tests, leaked secrets, and vulnerable packages/images on every PR, and securely publish verified builds to ECR on `main`.
3. **Line-by-line highlights (`ci.yml`):**
   - **Lines 12–13:** `permissions: contents: read` enforces least privilege on `GITHUB_TOKEN` globally.
   - **Lines 15–17:** `concurrency:` cancels redundant old CI runs on the same PR branch when new commits are pushed.
   - **Lines 23–47 (`test` job):** Uses SHA-pinned `actions/checkout@3d3c42e5...` and `actions/setup-python@6d4fd22b...`, checks dependency integrity (`pip check`), and runs `pytest -v`.
   - **Lines 52–75 (`security-scan` job):** Checks out full Git history (`fetch-depth: 0`) for `gitleaks/gitleaks-action@e0c47f4f...`, then runs `aquasecurity/trivy-action@ed142fd0...` (`scan-type: "fs"`, `exit-code: "1"`).
   - **Lines 80–96 (`sonarqube` job):** Runs `SonarSource/sonarqube-scan-action@70bad232...` only when `vars.SONAR_ENABLED == 'true'`.
   - **Lines 101–128 (`docker-build-and-scan` job):** `needs: [test, security-scan]` prevents wasting build time if tests/scans fail; builds the image locally (`push: false`, `load: true`) and scans it with Trivy (`exit-code: "1"`).
   - **Lines 133–193 (`publish-ecr-and-gitops` job):** Runs *only* on `push` to `main` when `vars.AWS_ECR_ENABLED == 'true'`. Requests OIDC `id-token: write`, assumes `secrets.AWS_ROLE_ARN` via `aws-actions/configure-aws-credentials@45666896...`, logs into ECR (`aws-actions/amazon-ecr-login@7290e214...`), pushes immutable `sha-<7>` tag, and updates `environments/eks-dev/values.yaml` in `cloudops-gitops` when `vars.GITOPS_SYNC_ENABLED == 'true'`.
4. **Connections:** `ci.yml` uses `AWS_ROLE_ARN` output from `terraform/modules/iam-oidc/` and `ECR_REPOSITORY` from `terraform/modules/ecr/`, and updates `cloudops-gitops/environments/eks-dev/values.yaml`.
5. **If changed/removed:** Removing `exit-code: "1"` turns Trivy into advisory-only mode so vulnerable images could reach ECR. Replacing commit SHAs with `@v4` weakens supply-chain security.
6. **How to test:** Locally simulate every CI gate using `bash scripts/verify.sh`; on GitHub, push a feature branch and open a PR after `gh auth login`.

---

### D. Terraform Infrastructure (`terraform/`)

1. **What are these files?** Modular AWS IaC organized into `bootstrap/` (S3 state bucket), 4 reusable modules (`vpc`, `ecr`, `iam-oidc`, `eks`), root orchestration (`versions.tf`, `providers.tf`, `variables.tf`, `main.tf`, `outputs.tf`, `backend.tf.example`), and `environments/dev/`.
2. **Why did we create them?** To provision secure, tagged AWS infrastructure reproducibly with native S3 state locking and cost-control switches.
3. **Important file walkthroughs:**
   - **`terraform/bootstrap/main.tf`:** Creates the S3 bucket with `aws_s3_bucket_versioning` (`Enabled`), `AES256` server-side encryption (`#trivy:ignore:AWS-0132` documented to avoid `$1/mo` KMS CMK cost), `aws_s3_bucket_public_access_block` (all 4 flags `true`), and `lifecycle { prevent_destroy = true }`.
   - **`terraform/backend.tf.example` & `environments/dev/backend.hcl.example`:** Configures `backend "s3"` with `use_lockfile = true` and `encrypt = true` (Terraform `1.17.2` native `.tflock` locking without DynamoDB).
   - **`terraform/main.tf` (Lines 10–47):** Calls `module "vpc"`, `module "ecr"`, `module "github_oidc"`, and `module "eks"` with `count = var.enable_eks ? 1 : 0` (so EKS `$0.10/hr` only runs during live cloud demos).
   - **`terraform/modules/vpc/main.tf`:** Creates VPC `10.0.0.0/16`, 2 public + 2 private subnets across 2 AZs (`map_public_ip_on_launch = false`), Internet Gateway, free S3 Gateway VPC Endpoint (`aws_vpc_endpoint.s3`), optional single NAT Gateway (`count = var.enable_nat_gateway ? 1 : 0`), and `app_workload` Security Group allowing inbound `8080` only from `var.vpc_cidr` and outbound HTTPS `443` / VPC DNS `53`.
   - **`terraform/modules/ecr/main.tf`:** Sets `image_tag_mutability = "IMMUTABLE"`, `scan_on_push = true`, `AES256`, and lifecycle rule keeping only 10 tagged images (expiring untagged after 1 day).
   - **`terraform/modules/iam-oidc/main.tf` (Lines 38–44 & 58–79):**
     ```hcl
     condition {
       test     = "StringEquals"
       variable = "token.actions.githubusercontent.com:sub"
       values   = ["repo:${var.github_owner}/${var.github_repo}:ref:refs/heads/${var.allowed_branch}"]
     }
     ```
     Strictly limits role assumption to your single repo + `main` branch, and scopes `ecr:PutImage` / layer actions strictly to `[var.ecr_repository_arn]`.
   - **`terraform/modules/eks/main.tf`:** Creates 7-day CloudWatch log groups (`/aws/eks/<cluster>/cluster` and `/aws/cloudops/<cluster>/application`), cluster & node IAM roles (including `AmazonEC2ContainerRegistryReadOnly` and `CloudWatchAgentServerPolicy`), `aws_eks_cluster` (`version = "1.36"`, `enabled_cluster_log_types = ["api", "audit", "authenticator"]`), managed node group (`t3.medium`, `desired_size = 2`, `disk_size = 20` in private subnets), and EKS IRSA OIDC provider.
4. **Connections:** `dev.tfvars` configures `ap-south-1` and `enable_eks = false` / `enable_nat_gateway = false`. Terraform outputs provide `github_actions_role_arn` and `ecr_repository_url` for GitHub Actions and `cloudops-gitops/environments/eks-dev/values.yaml`.
5. **If changed/removed:** Deleting `prevent_destroy` or `versioning` risks losing state history; widening `token.actions.githubusercontent.com:sub` to `*` would let *any* GitHub repo push to your ECR! Setting `enable_eks = true` and forgetting to destroy incurs `~$179/month` if NAT Gateway is also on.
6. **How to test:**
   ```bash
   cd terraform
   terraform fmt -check -recursive
   terraform init -backend=false
   terraform validate
   trivy config --severity HIGH,CRITICAL --exit-code 1 .
   ```

---

### E. Helm Chart, ArgoCD & Local Kind (`cloudops-gitops/` & `kubernetes/local/kind-config.yaml`)

1. **What are these files?** `helm/cloudops-app/` is the parameterized Kubernetes package; `environments/dev/values.yaml` and `environments/eks-dev/values.yaml` hold environment overrides; `argocd/project.yaml` and `argocd/application-dev.yaml` configure ArgoCD GitOps sync; `kind-config.yaml` defines the local 2-node Kind cluster.
2. **Why did we create them?** To deploy the app cleanly with Pod Security best practices, separate Kind vs EKS config without duplicating YAML, and let ArgoCD reconcile Git state automatically.
3. **Key template snippet (`cloudops-gitops/helm/cloudops-app/templates/deployment.yaml`):**
   - **Lines 17–20:** Injects `podAnnotations` (`prometheus.io/scrape: "true"`, `/metrics`, `8080`) for Prometheus pod discovery.
   - **Lines 23–25 & 30–31:** Disables `automountServiceAccountToken` (least privilege—the Flask app doesn't call the Kubernetes API!) and applies `podSecurityContext` (`runAsNonRoot: true`, `runAsUser: 10001`, `seccompProfile: RuntimeDefault`) and `containerSecurityContext` (`allowPrivilegeEscalation: false`, `readOnlyRootFilesystem: true`, `capabilities.drop: ["ALL"]`).
   - **Lines 43–58:** Configures `livenessProbe` (`/health`) and `readinessProbe` (`/ready`) on named port `http` (`8080`).
   - **Lines 61–71:** Mounts `emptyDir` at `/tmp` and `/home/appuser/.gunicorn` so Gunicorn can create its control socket even though the container root filesystem is read-only (`readOnlyRootFilesystem: true`).
   - **`argocd/application-dev.yaml` (Lines 10–33):** Points ArgoCD at `helm/cloudops-app` using `../../environments/dev/values.yaml`, deploys into `cloudops-dev` (`CreateNamespace=true`), and enables `automated: { prune: true, selfHeal: true }` with retry backoff.
4. **Connections:** `environments/dev/values.yaml` uses `NodePort: 30080`, which maps directly to `hostPort: 8080` in `kubernetes/local/kind-config.yaml`! `environments/eks-dev/values.yaml` uses `ClusterIP` (avoiding `~$18/mo` AWS ALB charges during short demos) and gets its `image.tag` updated by `ci.yml`.
5. **If changed/removed:** Removing the `/home/appuser/.gunicorn` `emptyDir` mount while `readOnlyRootFilesystem: true` is active causes Gunicorn to crash at startup (`Read-only file system`). Removing `selfHeal: true` disables automatic drift correction.
6. **How to test:**
   ```bash
   cd cloudops-gitops
   helm lint helm/cloudops-app -f environments/dev/values.yaml
   helm template cloudops-app helm/cloudops-app -f environments/dev/values.yaml | trivy config --severity HIGH,CRITICAL -
   ```

---

### F. Monitoring, Alerting & Helper Scripts (`monitoring/`, `scripts/`, `Makefile`)

1. **What are these files?**
   - `monitoring/prometheus/values-kind.yaml`: Configures `kube-prometheus-stack` with 2-day retention, 15s scrape interval, low CPU/RAM requests for Kind/small EKS, and a `cloudops-app` pod scrape job matching `prometheus.io/scrape: "true"` in namespace `cloudops-dev`.
   - `monitoring/alerts/cloudops-alerts.yaml`: Defines 4 `PrometheusRule` alerts (`CloudOpsHighErrorRate` >5%, `CloudOpsHighLatencyP95` >0.5s, `CloudOpsPodDown`, `CloudOpsHighContainerRestarts` >2 in 10m).
   - `monitoring/grafana/cloudops-dashboard.json`: 7-panel dashboard covering request rate, 4xx/5xx error rate, p95 latency, available pods, restarts, CPU, and memory working set.
   - `scripts/setup.sh`: Installs pinned WSL2 CLI tools with SHA-256 verification.
   - `scripts/verify.sh`: Runs local Gitleaks, Trivy, `terraform validate`, and `helm lint`.
   - `scripts/aws-preflight.sh`: Verifies non-root AWS CLI credentials without printing secrets.
   - `scripts/cleanup-local.sh`: Deletes `cloudops-local` Kind cluster without touching AWS.
   - `Makefile`: Provides `make setup`, `make verify`, `make helm-lint`, `make kind-up`, `make kind-down`.
2. **If changed/removed:** Removing the `additionalScrapeConfigs` relabeling in `values-kind.yaml` prevents Prometheus from scraping `cloudops-api` `/metrics` (unless a `ServiceMonitor` is added instead).
3. **How to test:** Run `bash scripts/verify.sh` today; deploy `values-kind.yaml` and `cloudops-alerts.yaml` once Kind is active.

> **Layer 3 Self-Test:** Open `cloudops-app/Dockerfile`, `cloudops-app/.github/workflows/ci.yml`, and `terraform/modules/iam-oidc/main.tf` side by side and explain how `USER 10001`, `id-token: write`, and `token.actions.githubusercontent.com:sub` protect each layer.

---

# Layer 4 – Troubleshooting Understanding (26 Real-World Scenarios)

> **Safety Warning:** Never run `kubectl delete namespace`, `terraform destroy`, `terraform force-unlock`, or `git push --force` blindly during an incident. Always inspect state and logs first.

## Beginner Scenarios (1–9)

### Scenario 1: GitHub Actions `test` Job Fails on Pull Request
1. **Situation:** You open a PR in `cloudops-app`, and the `Unit Tests & Dependency Check` job turns red.
2. **Possible Root Causes:** Broken assertion in `tests/test_app.py`, syntax/import error in `src/app.py`, or missing/conflicting package in `requirements-dev.txt` failing `pip check`.
3. **Commands to Investigate:** `gh run view --log-failed` (or GitHub Actions UI log) and locally `cd cloudops-app && pytest -v && pip check`.
4. **How to Identify Actual Root Cause:** Check whether `pip check` failed (dependency mismatch) or `pytest` printed `FAILED tests/test_app.py::...` with a traceback.
5. **Step-by-Step Resolution:** Fix the bug or test locally on your feature branch, run `pytest -v` until `6 passed` (or more), commit, and push—CI automatically cancels the old run (`concurrency`) and re-runs.
6. **Production Prevention:** Keep branch protection on `main` requiring `test` to pass before merge; run `pytest -v` locally before pushing.
7. **Interview-Ready Explanation:** *"CI acts as an automated gatekeeper; when `pytest` or `pip check` exits non-zero, `needs: [test, security-scan]` prevents Docker builds or ECR pushes from running on broken code."*

### Scenario 2: Docker Image Build Fails on `COPY` or `pip install`
1. **Situation:** `docker build -t cloudops-api:0.1.0 .` fails mid-build.
2. **Possible Root Causes:** Wrong build context directory, `.dockerignore` accidentally excluding `requirements.txt` or `src/`, typo in pinned version in `requirements.txt`, or offline/DNS failure during `pip install`.
3. **Commands to Investigate:** `docker build --progress=plain -t cloudops-api:0.1.0 .` and inspect `.dockerignore` and `requirements.txt`.
4. **How to Identify Actual Root Cause:** Read the failing `#step` line: `failed to compute cache key: "/requirements.txt": not found` means wrong directory or `.dockerignore` block; `No matching distribution` means bad PyPI version or network issue.
5. **Step-by-Step Resolution:** Run `docker build` from `cloudops-app/`, verify `requirements.txt` is NOT in `.dockerignore`, verify pinned versions (`Flask==3.1.3`), and retry.
6. **Production Prevention:** Pin tested versions in `requirements.txt` and run `docker-build-and-scan` on every PR.
7. **Interview-Ready Explanation:** *"I always use `--progress=plain` to pinpoint the exact failing layer and verify both the build context path and `.dockerignore` rules."*

### Scenario 3: Wrong Docker Image Tag Deployed (`ErrImagePull` / Wrong Version)
1. **Situation:** `cloudops-gitops/environments/eks-dev/values.yaml` points to `tag: "sha-1234567"` or `latest`, which doesn't exist in ECR or runs stale code.
2. **Possible Root Causes:** Manual typo in `values.yaml`, CI pushed `sha-abc1234` but Helm used `0.1.0`, or `:latest` cached an older image on a node.
3. **Commands to Investigate:** `kubectl describe pod -n cloudops-dev -l app.kubernetes.io/name=cloudops-app` and `aws ecr list-images --repository-name cloudops-api --region ap-south-1`.
4. **How to Identify Actual Root Cause:** Compare `Image:` in `kubectl describe pod` against actual tags in ECR (`list-images`) or local Docker (`docker images`).
5. **Step-by-Step Resolution:** Fix `image.tag` in `cloudops-gitops/environments/.../values.yaml` to an existing immutable tag, commit, and push so ArgoCD reconciles.
6. **Production Prevention:** Enforce `IMMUTABLE` tags in ECR (`terraform/modules/ecr`), let CI write the exact `${GITHUB_SHA::7}` tag automatically, and never use `:latest`.
7. **Interview-Ready Explanation:** *"Using immutable SHA tags written automatically by CI prevents human typos and ensures every pod maps to an exact Git commit."*

### Scenario 4: Trivy Vulnerability Scan Fails Pipeline (`exit-code: "1"`)
1. **Situation:** Trivy reports `HIGH` or `CRITICAL` vulnerabilities in `cloudops-api` and fails the build.
2. **Possible Root Causes:** Outdated OS packages in `python:3.12-slim` (like `libzstd1` `CVE-2026-124851`), vulnerable Python library, or stale `pip`/`ensurepip` SBOM metadata (`setuptools 70.3.0` `CVE-2025-47273`—an actual issue we resolved!).
3. **Commands to Investigate:** `trivy image --severity HIGH,CRITICAL --ignore-unfixed cloudops-api:0.1.0` and `trivy fs --scanners vuln,misconfig,secret .`.
4. **How to Identify Actual Root Cause:** Read Trivy's table columns: `Target`, `Library`, `Installed Version`, and `Fixed Version`.
5. **Step-by-Step Resolution:** Upgrade the pinned package in `requirements.txt`, run `apt-get upgrade` in `Dockerfile`, or strip unnecessary build-time tools (`pip`, `setuptools`, `ensurepip`) from the runtime image, then rebuild and re-scan.
6. **Production Prevention:** Run Trivy in CI on every PR with `ignore-unfixed: true` and `exit-code: "1"`, and rebuild images regularly on base-image updates.
7. **Interview-Ready Explanation:** *"In our project, Trivy caught both `libzstd1` in Debian and a stale `setuptools 70.3.0` entry inside `pip`'s vendored SBOM; patching OS packages and removing `pip`/`ensurepip` from the final image achieved zero HIGH/CRITICAL CVEs."*

### Scenario 5: Gitleaks Flags False Positive or Real Secret in Repo
1. **Situation:** `gitleaks` exits with code `1` (`WRN leaks found: 1`).
2. **Possible Root Causes:** A real API key/`.env` file was committed, **or** `gitleaks dir` scanned `.venv/` site-packages (which actually happened to us on `setuptools/_distutils/msvccompiler.py`!).
3. **Commands to Investigate:** `gitleaks git --no-banner --redact -v` (always use `--redact` so secrets never print to logs!).
4. **How to Identify Actual Root Cause:** Check `File:` and `RuleID:` in Gitleaks output: `.venv/...` is an untracked local dependency folder; `src/...` or `.env` in Git history is a real leak.
5. **Step-by-Step Resolution:** For `.venv` noise, run `gitleaks git` (which scans Git-tracked files only). For a real leaked key: **revoke/rotate the credential immediately**, remove it from code/history, and never commit `.env`.
6. **Production Prevention:** Maintain `.gitignore`, use GitHub OIDC instead of static AWS keys, and keep `gitleaks-action` in `ci.yml`.
7. **Interview-Ready Explanation:** *"If Gitleaks catches a real secret, step one is always rotating the secret immediately—simply deleting it in a new commit leaves it inside Git history."*

### Scenario 6: Docker Desktop Works on Windows, But `docker` Command Fails in Ubuntu WSL2
1. **Situation:** Running `kind create cluster` or `docker ps` inside Ubuntu WSL2 fails with *"The command 'docker' could not be found in this WSL 2 distro"*.
2. **Possible Root Causes:** Docker Desktop WSL2 integration for the `Ubuntu` distro is turned off, or Docker Desktop is not running on Windows.
3. **Commands to Investigate:** In WSL: `docker info 2>&1`; on Windows: `wsl -l -v` and check if `Docker Desktop` process is running.
4. **How to Identify Actual Root Cause:** `WSL integration` message explicitly indicates Docker Desktop hasn't exposed its socket to Ubuntu.
5. **Step-by-Step Resolution:** Open **Docker Desktop → Settings → Resources → WSL integration**, toggle **Ubuntu** ON, click **Apply & restart**, then verify `docker version` inside WSL2.
6. **Production Prevention:** Include WSL integration verification in onboarding checklists (`docs/decisions.md` & `scripts/setup.sh`).
7. **Interview-Ready Explanation:** *"Docker Desktop on Windows runs the Linux engine inside a lightweight WSL2 VM and shares its CLI socket only with distros explicitly enabled in WSL Integration settings."*

### Scenario 7: Kubernetes Pod Stuck in `ImagePullBackOff` or `ErrImagePull`
1. **Situation:** `kubectl get pods -n cloudops-dev` shows status `ImagePullBackOff`.
2. **Possible Root Causes:** In **Kind**, the local image `cloudops-api:0.1.0` wasn't loaded into Kind nodes (`kind load docker-image`); in **EKS**, wrong ECR URL/tag, or node IAM role lacks `AmazonEC2ContainerRegistryReadOnly`, or private nodes lack ECR network/NAT/VPC endpoint access.
3. **Commands to Investigate:** `kubectl describe pod <pod> -n cloudops-dev` (read the `Events:` section at the bottom).
4. **How to Identify Actual Root Cause:** Look at the exact pull error: `pull access denied` / `manifest unknown` = missing image or wrong tag; `no basic auth credentials` / `403` = IAM/ECR auth issue; `i/o timeout` = missing NAT Gateway or ECR VPC endpoint.
5. **Step-by-Step Resolution:** On Kind: `kind load docker-image cloudops-api:0.1.0 --name cloudops-local`. On EKS: fix `image.repository`/`tag` in `eks-dev/values.yaml`, verify node IAM policy, or enable NAT Gateway / ECR VPC endpoints.
6. **Production Prevention:** Use `IMMUTABLE` tags written by CI, test Kind image loading in local scripts, and attach `AmazonEC2ContainerRegistryReadOnly` in Terraform (`modules/eks`).
7. **Interview-Ready Explanation:** *"`kubectl describe pod` Events distinguish network timeouts, IAM 403 auth failures, and missing image tags within seconds."*

### Scenario 8: Kubernetes Pod Stuck in `CrashLoopBackOff`
1. **Situation:** Pod starts, exits immediately, and Kubernetes restarts it with increasing backoff delays (`CrashLoopBackOff`).
2. **Possible Root Causes:** Gunicorn failing to write control socket when `readOnlyRootFilesystem: true` lacks `emptyDir` mounts, Python import/syntax error, or missing environment variable.
3. **Commands to Investigate:**
   ```bash
   kubectl logs <pod> -n cloudops-dev --previous
   kubectl describe pod <pod> -n cloudops-dev
   ```
4. **How to Identify Actual Root Cause:** `--previous` shows stdout/stderr from the crashed container (e.g., `PermissionError` or `Read-only file system: '/home/appuser/.gunicorn'`), while `describe pod` shows `Last State: Terminated, Exit Code: 1` (app error) or `137` (`OOMKilled`).
5. **Step-by-Step Resolution:** Ensure `deployment.yaml` mounts `emptyDir` at `/tmp` and `/home/appuser/.gunicorn`, fix code bug in `cloudops-app`, rebuild/push, and roll out via GitOps.
6. **Production Prevention:** Test images locally (`docker run --read-only --tmpfs /tmp ...`) and validate Helm charts in Kind before EKS.
7. **Interview-Ready Explanation:** *"Always check `kubectl logs --previous` and the `Exit Code` in `describe pod`—exit code `1` points to app/filesystem startup errors, whereas `137` usually means `OOMKilled`."*

### Scenario 9: Kubernetes `Service` Not Accessible (`Connection Refused` or Timeout)
1. **Situation:** Pods are `Running`, but `curl http://127.0.0.1:8080` (Kind) or `port-forward` fails.
2. **Possible Root Causes:** Service selector labels don't match Pod labels, `targetPort` doesn't match Gunicorn port `8080`, pods are `0/1 Ready` (failing `/ready`), or Kind `extraPortMappings` (`30080`) doesn't match `service.nodePort`.
3. **Commands to Investigate:**
   ```bash
   kubectl get svc,endpoints -n cloudops-dev
   kubectl get pods -n cloudops-dev --show-labels
   ```
4. **How to Identify Actual Root Cause:** If `kubectl get endpoints` shows `<none>`, either pod selectors mismatch or pods aren't passing `readinessProbe`.
5. **Step-by-Step Resolution:** Align `selectorLabels` and `targetPort: 8080`, verify `nodePort: 30080` matches `kind-config.yaml`, or use `kubectl port-forward svc/cloudops-app 8080:80 -n cloudops-dev`.
6. **Production Prevention:** Use Helm `_helpers.tpl` shared selector labels across `deployment.yaml` and `service.yaml`.
7. **Interview-Ready Explanation:** *"Checking `kubectl get endpoints` immediately tells you whether Kubernetes found healthy `Ready` pods matching the Service selector."*

---

## Intermediate Scenarios (10–18)

### Scenario 10: Failed `readinessProbe` vs `livenessProbe` Behavior
1. **Situation:** `APP_HEALTHY=false` (or a bad config) is deployed; traffic stops or pods keep restarting.
2. **Possible Root Causes:** `/ready` returning HTTP `503`, `/health` returning HTTP `503`, or Gunicorn taking longer than `initialDelaySeconds`.
3. **Commands to Investigate:** `kubectl describe pod <pod> -n cloudops-dev` (look for `Warning Unhealthy: Readiness probe failed` or `Liveness probe failed`) and `kubectl logs <pod> -n cloudops-dev`.
4. **How to Identify Actual Root Cause:** `Readiness probe failed` keeps the pod `Running` (`0/1 Ready`) and removes it from Service Endpoints; `Liveness probe failed` triggers kubelet to kill and restart the container.
5. **Step-by-Step Resolution:** Inspect logs to see why `/health` or `/ready` returned `503`, revert the bad config/image in `cloudops-gitops`, and wait for ArgoCD to restore `1/1 Ready`.
6. **Production Prevention:** Keep liveness lightweight (`/health`), separate readiness (`/ready`), and never let bad readiness kill healthy pods from a previous ReplicaSet during a rolling update.
7. **Interview-Ready Explanation:** *"During a bad rollout, Kubernetes keeps old `Ready` pods serving traffic while new pods fail `/ready`, preventing full outage while alerting engineers."*

### Scenario 11: Pods Stuck in `Pending` State
1. **Situation:** `kubectl get pods -n cloudops-dev` shows `Pending` indefinitely.
2. **Possible Root Causes:** Insufficient CPU/memory on Kind or `t3.medium` EKS nodes, node `NotReady`, or too many pods on small EC2 instance (AWS VPC CNI ENI IP limit—e.g. `t3.small` only allows 11 pods!).
3. **Commands to Investigate:** `kubectl describe pod <pod> -n cloudops-dev` and `kubectl describe nodes`.
4. **How to Identify Actual Root Cause:** `Events` shows `FailedScheduling: 0/2 nodes are available: Insufficient cpu` or `Insufficient memory` or `Too many pods`.
5. **Step-by-Step Resolution:** Right-size `resources.requests` (`50m` CPU / `64Mi` RAM in `values.yaml`), scale down non-essential demo workloads, or increase `desired_nodes` / use `t3.medium` (17 pods max) instead of `t3.small`.
6. **Production Prevention:** Set realistic `requests` and `limits` on every container and tune monitoring resources (`values-kind.yaml`).
7. **Interview-Ready Explanation:** *"`Pending` means the Kubernetes scheduler cannot place the pod onto any node—almost always CPU/RAM exhaustion or AWS VPC CNI pod-per-node ENI limits."*

### Scenario 12: Amazon ECR Authentication Failure (`no basic auth credentials` / `403`)
1. **Situation:** `docker push` to ECR fails in GitHub Actions or local WSL.
2. **Possible Root Causes:** Missing `aws-actions/amazon-ecr-login` step, expired 12-hour local ECR Docker token, wrong AWS region (`us-east-1` vs `ap-south-1`), or IAM role missing `ecr:InitiateLayerUpload` / `ecr:PutImage`.
3. **Commands to Investigate:** Inspect `publish-ecr-and-gitops` logs in GitHub Actions; locally run `bash scripts/aws-preflight.sh` and check `aws ecr get-login-password --region ap-south-1`.
4. **How to Identify Actual Root Cause:** `401 Unauthorized` = missing/expired `docker login`; `AccessDeniedException` = IAM policy missing action or wrong ECR ARN.
5. **Step-by-Step Resolution:** Verify `ECR_REGISTRY`, `ap-south-1`, and `ecr_repository_arn` in `terraform/modules/iam-oidc/main.tf`.
6. **Production Prevention:** Automate login via `aws-actions/amazon-ecr-login` after `configure-aws-credentials` in CI.
7. **Interview-Ready Explanation:** *"ECR tokens expire every 12 hours, so local sessions must re-run `aws ecr get-login-password`, while CI gets fresh tokens on every OIDC job run."*

### Scenario 13: GitHub OIDC `Not authorized to perform sts:AssumeRoleWithWebIdentity`
1. **Situation:** `configure-aws-credentials` step in `ci.yml` fails to assume `secrets.AWS_ROLE_ARN`.
2. **Possible Root Causes:** Missing `permissions: id-token: write` on the job, wrong `github_owner` in `dev.tfvars`, running on a PR or non-`main` branch (blocked by `sub` condition!), or missing GitHub OIDC provider in IAM.
3. **Commands to Investigate:** Check `ci.yml` lines 139–141 (`id-token: write`), check Terraform `github_owner`/`github_repo`/`allowed_branch` in `modules/iam-oidc/main.tf`.
4. **How to Identify Actual Root Cause:** Verify the exact `sub` claim GitHub sends (`repo:<owner>/cloudops-app:ref:refs/heads/main`) vs the IAM role's Trust Policy in AWS.
5. **Step-by-Step Resolution:** Update `github_owner` in `terraform/environments/dev/dev.tfvars`, apply Terraform, verify `AWS_ROLE_ARN` secret in GitHub repo settings.
6. **Production Prevention:** Test OIDC role trust on a single `main` push and never loosen `sub` to `repo:*/*`.
7. **Interview-Ready Explanation:** *"This error usually means either `id-token: write` is missing in the workflow or the GitHub branch/repo `sub` claim doesn't match the IAM role's `StringEquals` trust condition."*

### Scenario 14: Terraform State Lock Error (`Error acquiring the state lock`)
1. **Situation:** `terraform plan` or `terraform apply` fails because a `.tflock` object exists in S3.
2. **Possible Root Causes:** Another teammate or CI run is currently applying Terraform, or a previous Terraform run crashed/was killed (`Ctrl+C`) before deleting `<key>.tflock`.
3. **Commands to Investigate:** Check who holds the lock in the error's `Lock Info: ID, Who, Created` output and check S3 bucket contents (`aws s3 ls s3://<bucket>/environments/dev/`).
4. **How to Identify Actual Root Cause:** Verify no active Terraform process is running locally or in CI.
5. **Step-by-Step Resolution:** Wait for any active run to finish. Only if you are 100% certain the previous process died permanently, run `terraform force-unlock <LOCK_ID>` (never run this while another `apply` is active, as it can corrupt state!).
6. **Production Prevention:** Run Terraform from a single controlled workflow/terminal with `use_lockfile = true` and avoid interrupting mid-apply.
7. **Interview-Ready Explanation:** *"Terraform 1.17's S3 native lockfile creates a `.tflock` file to protect state from concurrent writes; you must confirm no apply is running before using `force-unlock`."*

### Scenario 15: Terraform `prevent_destroy` Blocks Teardown of S3 Bootstrap Bucket
1. **Situation:** Running `terraform destroy` inside `terraform/bootstrap/` fails with `Instance cannot be destroyed` (`prevent_destroy = true`).
2. **Possible Root Causes:** Intentional safety lifecycle rule on `aws_s3_bucket.terraform_state` in `terraform/bootstrap/main.tf` (plus S3 bucket versioning keeps object versions!).
3. **Commands to Investigate:** Read `terraform/bootstrap/main.tf` lines 42–45.
4. **How to Identify Actual Root Cause:** Terraform explicitly prints `Resource aws_s3_bucket.terraform_state has lifecycle.prevent_destroy set`.
5. **Step-by-Step Resolution:** First confirm the main `terraform/` stack is 100% destroyed (`terraform state list` is empty). Only after explicit user confirmation, remove `prevent_destroy`, empty versioned objects in S3, and destroy cleanly.
6. **Production Prevention:** Keep `prevent_destroy = true` on state buckets so nobody accidentally deletes state before infrastructure is destroyed!
7. **Interview-Ready Explanation:** *"`prevent_destroy` is an intentional guardrail ensuring we never orphan live AWS resources by deleting the Terraform state bucket prematurely."*

### Scenario 16: IAM Permission Error During Terraform Apply or EKS Operation
1. **Situation:** `terraform apply` fails with `AccessDenied` (`is not authorized to perform: iam:CreateRole` or `eks:CreateCluster`).
2. **Possible Root Causes:** Your local IAM user/role lacks permissions for IAM/EKS/VPC creation, or an explicit `Deny` / SCP exists.
3. **Commands to Investigate:** `bash scripts/aws-preflight.sh` and `aws sts get-caller-identity` (never print secret keys).
4. **How to Identify Actual Root Cause:** AWS error message names the exact missing `Action` and `Resource` ARN.
5. **Step-by-Step Resolution:** Have an AWS admin attach scoped permissions for VPC, ECR, EKS, S3, CloudWatch, and IAM role creation (never switch to AWS root credentials!).
6. **Production Prevention:** Document minimum required IAM permissions and always verify identity with `aws-preflight.sh` before applying.
7. **Interview-Ready Explanation:** *"Never fix an `AccessDenied` error by switching to root or attaching `AdministratorAccess` permanently—add only the specific missing IAM permissions."*

### Scenario 17: ArgoCD Shows Application `OutOfSync`
1. **Situation:** ArgoCD UI/CLI shows status `OutOfSync` for `cloudops-dev`.
2. **Possible Root Causes:** A new commit landed in `cloudops-gitops` and ArgoCD hasn't polled yet (default 3 min), someone manually ran `kubectl scale` or `kubectl edit` (configuration drift!), or `selfHeal` is off/paused.
3. **Commands to Investigate:**
   ```bash
   kubectl get application cloudops-dev -n argocd -o yaml
   argocd app diff cloudops-dev
   ```
4. **How to Identify Actual Root Cause:** `argocd app diff` highlights exact field differences between Git and live Kubernetes (e.g., `replicas: 3` in cluster vs `replicas: 2` in Git).
5. **Step-by-Step Resolution:** If manual drift occurred, ArgoCD with `selfHeal: true` automatically reverts it; otherwise trigger `argocd app sync cloudops-dev` or commit the intended change to Git.
6. **Production Prevention:** Enable `selfHeal: true` in `application-dev.yaml` and prohibit manual `kubectl edit` in production namespaces.
7. **Interview-Ready Explanation:** *"`OutOfSync` means live cluster state differs from Git—either a new GitOps commit is waiting to sync or someone caused manual configuration drift."*

### Scenario 18: ArgoCD `SyncFailed` or `Degraded` After Push
1. **Situation:** ArgoCD attempted to sync `cloudops-gitops`, but status shows `Synced / Degraded` or `ComparisonError`.
2. **Possible Root Causes:** Invalid Helm syntax in `values.yaml`, `AppProject` whitelist rejecting a new Kubernetes `kind` or `namespace` (`argocd/project.yaml`), unreachable private GitHub repo without credentials, or pods failing readiness probe.
3. **Commands to Investigate:**
   ```bash
   kubectl describe application cloudops-dev -n argocd
   kubectl get events -n cloudops-dev --sort-by='.lastTimestamp'
   ```
4. **How to Identify Actual Root Cause:** `ComparisonError` = Helm render/Git clone error; `SyncError` = RBAC/`AppProject` block; `Degraded` = Deployment pods failed to become Ready.
5. **Step-by-Step Resolution:** Run `helm lint` locally, ensure any new resource kind is allowed in `argocd/project.yaml` `namespaceResourceWhitelist`, or `git revert` the broken GitOps commit.
6. **Production Prevention:** Add `helm lint` and `helm template | trivy config` checks to `cloudops-gitops` before merging PRs.
7. **Interview-Ready Explanation:** *"Notice our `argocd/project.yaml` restricts allowed resource kinds (`Service`, `ServiceAccount`, `Deployment`), so adding an `Ingress` without updating `AppProject` cleanly blocks unauthorized resource creation."*

---

## Advanced Scenarios (19–26)

### Scenario 19: Gunicorn Crash Under `readOnlyRootFilesystem: true`
1. **Situation:** Container works in `docker run`, but crashes in Kubernetes (`CrashLoopBackOff`) after enabling `readOnlyRootFilesystem: true`.
2. **Possible Root Causes:** Gunicorn writes `/home/appuser/.gunicorn/gunicorn.ctl` (we saw this exact line in Phase 2 `docker logs`!) or Python temp files to `/tmp`.
3. **Commands to Investigate:** `kubectl logs <pod> -n cloudops-dev --previous`.
4. **How to Identify Actual Root Cause:** Log shows `[Errno 30] Read-only file system: '/home/appuser/.gunicorn'`.
5. **Step-by-Step Resolution:** Keep `readOnlyRootFilesystem: true` (for security!) and mount writable `emptyDir` volumes at `/tmp` and `/home/appuser/.gunicorn` (already implemented in `deployment.yaml` lines 61–71!).
6. **Production Prevention:** Test containers locally with `docker run --read-only --tmpfs /tmp` before deploying to Kubernetes.
7. **Interview-Ready Explanation:** *"Seeing Gunicorn's control socket log during Phase 2 container testing led us to mount `emptyDir` volumes in Helm so we get strict `readOnlyRootFilesystem: true` security without breaking Gunicorn."*

### Scenario 20: EKS Cluster API Unreachable (`kubectl` Timeout or `Unauthorized`)
1. **Situation:** After provisioning EKS in Phase 8, `kubectl get nodes` times out or returns `error: You must be logged in to the server (Unauthorized)`.
2. **Possible Root Causes:** `kubeconfig` not updated via `aws eks update-kubeconfig`, different IAM user running `kubectl` than the IAM identity that created the EKS cluster, or your laptop's public IP isn't in `allowed_api_cidrs`!
3. **Commands to Investigate:**
   ```bash
   aws sts get-caller-identity
   aws eks describe-cluster --name cloudops-dev-eks --region ap-south-1 --query 'cluster.resourcesVpcConfig'
   ```
4. **How to Identify Actual Root Cause:** Timeout = `allowed_api_cidrs` blocked your IP (default `127.0.0.1/32` placeholder!); `Unauthorized` = IAM principal mismatch with EKS cluster creator / Access Entries.
5. **Step-by-Step Resolution:** Refresh kubeconfig (`aws eks update-kubeconfig --region ap-south-1 --name cloudops-dev-eks`), verify your current `<IP>/32` is in `allowed_api_cidrs`, and confirm you're using the same IAM role/user that created the cluster.
6. **Production Prevention:** Never leave `0.0.0.0/0` permanently; pass your current `/32` IP dynamically via `-var="allowed_api_cidrs=[\"$(curl -s ifconfig.me)/32\"]"`.
7. **Interview-Ready Explanation:** *"Timeout vs `Unauthorized` separates network CIDR blocks (`public_access_cidrs`) from IAM-to-Kubernetes RBAC mapping."*

### Scenario 21: EKS Worker Nodes Cannot Join Cluster (`NodeCreationFailure` / `NotReady`)
1. **Situation:** EKS control plane exists, but `aws_eks_node_group` fails or `kubectl get nodes` shows `0` Ready nodes.
2. **Possible Root Causes:** Private subnets have `enable_nat_gateway = false` AND lack VPC Interface Endpoints (`ec2`, `ecr.api`, `ecr.dkr`, `sts`), so private nodes cannot register with the EKS control plane or pull pause containers!
3. **Commands to Investigate:** `aws eks describe-nodegroup --cluster-name cloudops-dev-eks --nodegroup-name cloudops-dev-eks-workers --region ap-south-1`.
4. **How to Identify Actual Root Cause:** Health issues report `Ec2SubnetInvalidConfiguration` or `NodeCreationFailure: Instances failed to join the kubernetes cluster`.
5. **Step-by-Step Resolution:** Enable `enable_nat_gateway = true` during the Phase 8 live EKS demo window (`terraform apply`), then disable/destroy immediately after the demo.
6. **Production Prevention:** Parameterize `enable_nat_gateway` alongside `enable_eks` so private nodes always have outbound connectivity during live EKS runs.
7. **Interview-Ready Explanation:** *"Because our worker nodes sit securely in private subnets, they need either a NAT Gateway or private VPC Interface Endpoints to reach EKS and ECR APIs during bootstrap."*

### Scenario 22: Prometheus Not Collecting `cloudops-app` Metrics
1. **Situation:** Prometheus is running, but querying `http_requests_total` returns `Empty query result`.
2. **Possible Root Causes:** Pod annotations (`prometheus.io/scrape: "true"`) missing, Prometheus `additionalScrapeConfigs` not targeting namespace `cloudops-dev`, or `/metrics` returning non-200/wrong port (`5000` vs `8080`).
3. **Commands to Investigate:**
   ```bash
   kubectl port-forward svc/monitoring-kube-prometheus-prometheus 9090:9090 -n monitoring
   # Open http://localhost:9090/targets and check Target health for job "cloudops-app"
   kubectl get pod -n cloudops-dev -o yaml | grep -A4 annotations
   ```
4. **How to Identify Actual Root Cause:** Prometheus `/targets` UI shows either `0/0 active targets` (relabeling/namespace filter mismatch) or `DOWN` with connection error (`port` or `/metrics` path mismatch).
5. **Step-by-Step Resolution:** Verify `monitoring/prometheus/values-kind.yaml` `namespaces: [cloudops-dev]` and `deployment.yaml` annotations (`prometheus.io/port: "8080"`, `prometheus.io/path: "/metrics"`), then `helm upgrade` Prometheus.
6. **Production Prevention:** Keep scrape annotations in Helm `values.yaml` and test `/metrics` in unit tests (`test_metrics_endpoint_exposes_prometheus_metrics`).
7. **Interview-Ready Explanation:** *"I start at Prometheus's `/targets` page: missing targets point to service-discovery/relabeling rules, while `DOWN` targets point to ports, paths, or NetworkPolicies."*

### Scenario 23: Grafana Dashboard Shows "No Data"
1. **Situation:** Prometheus has metrics, or `cloudops-dashboard.json` loads in Grafana, but panels say `No data`.
2. **Possible Root Causes:** No HTTP traffic generated yet (`http_requests_total` labels only appear after `/` or `/health` is hit!), wrong Grafana time range, wrong Prometheus datasource selected, or `container_cpu_usage_seconds_total` label mismatch (`container!=""`).
3. **Commands to Investigate:** Generate traffic (`curl http://127.0.0.1:8080/`), check Prometheus `/graph` directly for `http_requests_total`, and inspect Grafana **Explore → Prometheus**.
4. **How to Identify Actual Root Cause:** Remember what we observed in Phase 1: `http_requests_total` is empty until at least one non-`/metrics` request arrives (`if endpoint != "/metrics"` in `src/app.py` line 95)!
5. **Step-by-Step Resolution:** Send traffic to `/` and `/health`, verify Prometheus returns series in Explore, and select the active Prometheus datasource in Grafana dashboard settings.
6. **Production Prevention:** Include traffic-smoke checks in verification scripts and test PromQL queries in Prometheus before exporting dashboard JSON.
7. **Interview-Ready Explanation:** *"In our Flask app, we exclude `/metrics` from incrementing `http_requests_total`, so new pods emit `cloudops_app_up` immediately and `http_requests_total` once user/probe traffic hits `/` or `/health`."*

### Scenario 24: CloudWatch Logs Missing for EKS Pods or Control Plane
1. **Situation:** EKS cluster is up, but `/aws/cloudops/cloudops-dev-eks/application` has no log streams.
2. **Possible Root Causes:** Control plane logs go to `/aws/eks/<cluster>/cluster` automatically, whereas application pod `stdout` logs require an in-cluster log forwarder (like Fluent Bit / CloudWatch Container Insights add-on) deployed into EKS, or `CloudWatchAgentServerPolicy` is missing on nodes.
3. **Commands to Investigate:**
   ```bash
   aws logs describe-log-groups --log-group-name-prefix /aws/ --region ap-south-1
   kubectl get pods -n amazon-cloudwatch
   ```
4. **How to Identify Actual Root Cause:** Empty `amazon-cloudwatch` namespace means the Fluent Bit / CloudWatch agent DaemonSet hasn't been installed yet; `AccessDenied` in Fluent Bit pod logs means missing `CloudWatchAgentServerPolicy`.
5. **Step-by-Step Resolution:** Verify `CloudWatchAgentServerPolicy` in `terraform/modules/eks/main.tf` (line 104), install the AWS CloudWatch Observability EKS add-on or Fluent Bit during Phase 8/9, and confirm JSON logs appear in CloudWatch Logs Insights.
6. **Production Prevention:** Keep log retention set to `7` days (`log_retention_days = 7`) so demo logs expire automatically instead of growing forever.
7. **Interview-Ready Explanation:** *"EKS control-plane logs (`api`, `audit`, `authenticator`) are native AWS settings, while application `stdout` logs need an in-cluster agent like Fluent Bit plus `CloudWatchAgentServerPolicy`."*

### Scenario 25: Helm Upgrade Fails Mid-Rollout (`Another operation is in progress`)
1. **Situation:** Manually testing `helm upgrade` in Phase 6 fails or leaves a release stuck in `pending-upgrade`.
2. **Possible Root Causes:** Previous `helm upgrade` was interrupted (`Ctrl+C`), or `--wait` timed out because new pods failed `/ready`.
3. **Commands to Investigate:**
   ```bash
   helm history cloudops-app -n cloudops-dev
   helm status cloudops-app -n cloudops-dev
   ```
4. **How to Identify Actual Root Cause:** `helm history` shows revision status `pending-upgrade` or `failed`.
5. **Step-by-Step Resolution:** Roll back safely to the last `deployed` revision (`helm rollback cloudops-app <revision> -n cloudops-dev`)—in ArgoCD-managed namespaces, revert the Git commit instead so ArgoCD doesn't overwrite your manual Helm rollback!
6. **Production Prevention:** Use `--atomic --timeout 3m` for manual Helm upgrades, or manage releases declaratively via ArgoCD + Git revert.
7. **Interview-Ready Explanation:** *"If ArgoCD manages the release, rolling back with `helm rollback` manually will be undone by `selfHeal: true`—you must roll back in Git."*

### Scenario 26: Pod Killed Repeatedly with Exit Code `137` (`OOMKilled`)
1. **Situation:** Under load testing, a pod restarts and `kubectl describe pod` shows `Reason: OOMKilled, Exit Code: 137`.
2. **Possible Root Causes:** Container memory exceeded `resources.limits.memory` (`192Mi` in `helm/cloudops-app/values.yaml`), or too many Gunicorn worker processes forked for the memory limit.
3. **Commands to Investigate:** `kubectl describe pod <pod> -n cloudops-dev` and `kubectl top pods -n cloudops-dev`.
4. **How to Identify Actual Root Cause:** `Last State: Terminated, Reason: OOMKilled, Exit Code: 137` confirms Linux kernel cgroup out-of-memory kill.
5. **Step-by-Step Resolution:** Measure actual memory under load (`2` Gunicorn workers + Python ~80–120 MiB), adjust `limits.memory` (e.g. `256Mi`) or tune Gunicorn workers in `cloudops-gitops`, and commit.
6. **Production Prevention:** Monitor `container_memory_working_set_bytes` in Grafana (`cloudops-dashboard.json` Panel 7) against limits before traffic spikes.
7. **Interview-Ready Explanation:** *"Exit code `137` (`128 + SIGKILL`) with `OOMKilled` means the container hit its cgroup `limits.memory`—fix it by either tuning worker counts or raising memory limits based on Grafana metrics."*

> **Layer 4 Self-Test:** If a pod is `Running` (`0/1 Ready`), `kubectl get endpoints` shows `<none>`, and `kubectl describe pod` shows `Readiness probe failed: HTTP probe failed with statuscode: 503`, what happened and how do you recover safely in GitOps?

---

# Layer 5 – Technical Decisions and Design Understanding

> Below, decisions **actually implemented** in our repository (`docs/decisions.md` + code) are separated from **future scaling recommendations**.

## 1. GitHub Actions Instead of Jenkins *(Implemented)*
1. **Problem:** We need automated CI on every PR and merge to `main` without maintaining extra servers or spending AWS budget on a CI VM.
2. **Selected Solution:** **GitHub Actions** (`cloudops-app/.github/workflows/ci.yml`) with actions pinned to full 40-char commit SHAs.
3. **Alternatives:** Self-hosted Jenkins on EC2, GitLab CI, AWS CodeBuild.
4. **Comparison:** Jenkins gives total plugin flexibility and runs on-prem, **but** requires managing an EC2 VM 24/7, patching Jenkins plugins, and storing AWS credentials. GitHub Actions is serverless, free for public repos, and integrates natively with GitHub PRs and OIDC.
5. **Why It Makes Sense Here:** Zero server cost, zero idle maintenance, and native OIDC token exchange with AWS IAM.
6. **Interview Answer:** *"We chose GitHub Actions over Jenkins because it removes EC2 CI server overhead and supports native short-lived OIDC tokens directly to AWS IAM."*

## 2. Docker (`python:3.12-slim` Hardened) Instead of VM/Host Python *(Implemented)*
1. **Problem:** Python `3.10` on Windows cannot even run Gunicorn (`fcntl` missing), and host dependencies drift across environments.
2. **Selected Solution:** Single-stage hardened `python:3.12-slim` image running as non-root UID `10001`, with OS patches and `pip`/`setuptools`/`ensurepip` stripped after install.
3. **Alternatives:** Running Python directly on EC2, `python:3.12-alpine`, or Google Distroless.
4. **Comparison:** `alpine` is slightly smaller (~50 MB less) **but** uses `musl` libc which causes slower wheel compilation for some Python C extensions. `python:3.12-slim` uses Debian `glibc` for reliability while stripping `pip` gave us `0` Trivy HIGH/CRITICAL CVEs.
5. **Why It Makes Sense Here:** Fast, compatible, non-root, and passes strict Trivy scans cleanly.
6. **Interview Answer:** *"We chose `python:3.12-slim` over `alpine` for glibc wheel compatibility, patched OS packages, and stripped `pip`/`ensurepip` so the production container has no package manager and zero HIGH/CRITICAL CVEs."*

## 3. Terraform (`v1.17.2` + Native S3 Lock) vs. Manual AWS Console *(Implemented)*
1. **Problem:** Clicking VPCs, subnets, IAM roles, ECR, and EKS in the AWS Console causes inconsistent setups and makes full teardown error-prone.
2. **Selected Solution:** Modular **Terraform `1.17.2`** with S3 remote state and native S3 locking (`use_lockfile = true`).
3. **Alternatives:** Manual AWS Console, AWS CloudFormation, AWS CDK, Pulumi.
4. **Comparison:** CloudFormation is AWS-only and verbose; CDK uses general-purpose languages; Terraform HCL is cloud-agnostic, super readable in interviews, and `1.17.2` removes the need for a DynamoDB lock table via `use_lockfile = true`.
5. **Why It Makes Sense Here:** Teaches portable IaC skills and guarantees safe `plan` review + clean `destroy` for cost control.
6. **Interview Answer:** *"Terraform gives us repeatable modules, `plan` previews before touching AWS, and in v1.17 native S3 `.tflock` locking without paying for or managing a DynamoDB table."*

## 4. AWS EKS (`1.36`) + Kind Local vs. Self-Managed Kubernetes *(Implemented as Config/Plan)*
1. **Problem:** Managing Kubernetes control planes (`etcd`, `kube-apiserver`, certificates, HA upgrades) on raw EC2 VMs takes deep ops time and breaks easily.
2. **Selected Solution:** **Kind (`v0.33.0`)** locally for `$0.00`, and **AWS EKS (`1.36`)** gated behind `enable_eks = false` for short live cloud demos.
3. **Alternatives:** `kubeadm` on EC2, k3s, AWS ECS / Fargate.
4. **Comparison:** Self-managed EC2 `kubeadm` avoids the `$0.10/hr` EKS fee **but** creates massive control-plane operational burden. EKS is industry-standard managed Kubernetes; Kind eliminates cloud cost during 90% of development.
5. **Why It Makes Sense Here:** Combines zero-cost daily iteration on Kind with real production EKS experience in `ap-south-1`.
6. **Interview Answer:** *"We use Kind for free local Kubernetes development and gate AWS EKS behind a Terraform boolean variable so we only pay `$0.10/hr` during live cloud validation."*

## 5. ArgoCD GitOps (Pull) vs. Manual `kubectl` / CI Push *(Implemented as Config)*
1. **Problem:** Having CI run `kubectl apply` or `helm upgrade` requires storing cluster-admin credentials in GitHub, and manual `kubectl edit` causes hidden configuration drift.
2. **Selected Solution:** **ArgoCD** inside the cluster watching `cloudops-gitops` with `selfHeal: true` and `prune: true`.
3. **Alternatives:** Manual `kubectl`/`helm`, GitHub Actions push (`azure/k8s-deploy`), Flux CD.
4. **Comparison:** Push CI is simpler for 1 cluster **but** widens credential blast radius. Flux is lighter-weight CLI-first; ArgoCD offers a clear visual topology UI and easy PR/interview demos.
5. **Why It Makes Sense Here:** Enforces pull-based security, visualizes sync/health status, and turns rollback into a simple `git revert`.
6. **Interview Answer:** *"With ArgoCD, GitHub Actions never touches our Kubernetes API; ArgoCD pulls declarative Helm state from `cloudops-gitops` and heals manual cluster drift automatically."*

## 6. Amazon ECR (`IMMUTABLE` Tags) vs. Docker Hub / GHCR *(Implemented in Terraform + CI)*
1. **Problem:** Public registries throttle pulls (`Docker Hub` rate limits) and external registries require managing `imagePullSecrets` inside EKS.
2. **Selected Solution:** Private **Amazon ECR** in `ap-south-1` with `IMMUTABLE` tags, `scan_on_push = true`, and a 10-image lifecycle policy.
3. **Alternatives:** Docker Hub, GitHub Container Registry (GHCR), Harbor.
4. **Comparison:** GHCR is free for public images **but** ECR integrates natively with EKS node IAM roles (`AmazonEC2ContainerRegistryReadOnly`) and VPC endpoints.
5. **Why It Makes Sense Here:** Seamless AWS IAM pull auth and minimal storage cost (`< $0.10/month`).
6. **Interview Answer:** *"ECR integrates directly with EKS node IAM roles without extra pull secrets, and `IMMUTABLE` tags guarantee every `sha-xxxxxxx` release stays traceable."*

## 7. Prometheus & Grafana vs. SaaS / CloudWatch Metrics *(Implemented as Config)*
1. **Problem:** SaaS APMs (Datadog/New Relic) and AWS Managed Prometheus/Grafana add significant recurring cost.
2. **Selected Solution:** Self-hosted `kube-prometheus-stack` (`monitoring/prometheus/values-kind.yaml`), custom `PrometheusRule` alerts, and `cloudops-dashboard.json`, paired with CloudWatch Logs (`7`-day retention) in EKS.
3. **Alternatives:** Datadog, AWS Managed Prometheus/Grafana, CloudWatch Container Insights.
4. **Comparison:** Managed tools save setup **but** cost more; `kube-prometheus-stack` runs identically on Kind and EKS for free (only using cluster RAM/CPU).
5. **Why It Makes Sense Here:** Zero extra SaaS cost and teaches real PromQL, scraping annotations, and Grafana dashboards.
6. **Interview Answer:** *"We run `kube-prometheus-stack` with tuned resource limits (`values-kind.yaml`) so the same PromQL alerts and Grafana dashboards work on both local Kind and AWS EKS."*

## 8. Separate `dev` (`Kind`) and `eks-dev` (`EKS`) Environments *(Implemented)*
1. **Problem:** Kind needs `NodePort 30080` and local image `cloudops-api:0.1.0` (`pullPolicy: IfNotPresent`), while EKS needs ECR URLs, `pullPolicy: Always`, and `ClusterIP` (with `port-forward`).
2. **Selected Solution:** One shared Helm chart (`helm/cloudops-app/`) with separate environment override files (`environments/dev/values.yaml` and `environments/eks-dev/values.yaml`).
3. **Alternatives:** Duplicating entire Kubernetes YAML folders per environment.
4. **Comparison:** Copy-pasted YAML drifts quickly; shared Helm templates + per-env `values.yaml` follow DRY (Don't Repeat Yourself).
5. **Why It Makes Sense Here:** Keeps security contexts and probes identical everywhere while swapping only image repo, tag, and service type.
6. **Interview Answer:** *"Using one Helm chart with environment-specific `values.yaml` files ensures our dev Kind cluster tests the exact same Deployment security posture as AWS EKS."*

## 9. IAM Least Privilege & GitHub OIDC vs. Static Access Keys *(Implemented in Terraform + CI)*
1. **Problem:** Static `AWS_ACCESS_KEY_ID` secrets never expire if leaked, and overly broad IAM policies expose the entire AWS account.
2. **Selected Solution:** GitHub OIDC (`modules/iam-oidc`) scoped to `repo:<owner>/cloudops-app:ref:refs/heads/main` + repository-scoped ECR push policy, plus `automountServiceAccountToken: false` on app pods.
3. **Alternatives:** Static IAM User keys in GitHub Secrets.
4. **Comparison:** Static keys are quick to paste **but** fail modern security audits; OIDC gives 15–60 min temporary STS credentials per workflow run.
5. **Why It Makes Sense Here:** Zero permanent credentials exist anywhere in GitHub or Git.
6. **Interview Answer:** *"GitHub OIDC eliminates static AWS credentials completely, and the `sub` trust condition guarantees only merges to `main` in our specific repo can assume the ECR push role."*

## 10. Separate `cloudops-app` & `cloudops-gitops` Repos (GitOps Pattern) *(Implemented)*
1. **Problem:** A single monorepo mixes source commits with deployment tag bumps and risks CI loops.
2. **Selected Solution:** Two independent Git repos: `cloudops-app` (code + CI) and `cloudops-gitops` (Helm + ArgoCD).
3. **Alternatives:** Single monorepo with `[skip ci]` commit filters.
4. **Comparison:** `[skip ci]` hacks break easily; two repos give clean RBAC boundaries and pure release audit logs.
5. **Why It Makes Sense Here:** Mirrors enterprise GitOps teams where CI writes tags to a dedicated config repo.
6. **Interview Answer:** *"Separating `cloudops-app` and `cloudops-gitops` prevents CI loops, gives a clean release history, and lets teams restrict production deployment approvals separately from app code."*

## 11. How We Control & Reduce AWS Costs *(Implemented Strategy)*
1. **Problem:** Leaving EKS (`$0.10/hr`), NAT Gateways (`~$0.056/hr`), and ALBs (`~$18+/mo`) running 24/7 surprises learners with `~$180+/month` bills.
2. **Selected Solution:**
   - **Local Kind first (`$0`)** for Phases 6, 7, 9, 10.
   - **Region `ap-south-1`**, `enable_eks = false` & `enable_nat_gateway = false` by default in Terraform.
   - **ClusterIP + `kubectl port-forward`** in `eks-dev/values.yaml` instead of spinning up an AWS ALB.
   - **Free S3 Gateway Endpoint** (`modules/vpc`), **SSE-S3 (`AES256`)** instead of `$1/mo` KMS CMKs, **7-day CloudWatch retention**, and **ECR 10-image lifecycle expiry**.
3. **Interview Answer:** *"By developing on Kind, gating EKS and NAT Gateway behind Terraform booleans, using `ClusterIP` with `port-forward` instead of a Load Balancer, and keeping CloudWatch retention at 7 days, our entire live cloud demo costs under \$1."*

## 12. Future Improvements: Scaling to Hundreds of Applications *(Not Implemented — Architecture Recommendation)*
If this platform grew from 1 microservice to 200+ microservices across multiple teams, here is what we would evolve next:
1. **ArgoCD `ApplicationSet` (Matrix / Git Directory Generators):** Auto-generate ArgoCD `Application` objects for every service folder instead of writing one YAML per app.
2. **Reusable GitHub Actions Workflows (`workflow_call`):** Centralize lint/test/Trivy/OIDC build logic in a platform repo so 200 app repos don't copy-paste `ci.yml`.
3. **AWS Load Balancer Controller + Ingress + ExternalDNS + Cert-Manager:** Replace `port-forward` with TLS HTTPS domains (`api.company.com`).
4. **External Secrets Operator (AWS Secrets Manager) & Karpenter:** Sync real database/API secrets securely into pods and autoscale right-sized Spot/On-Demand nodes automatically.
5. **Progressive Delivery (Argo Rollouts) & KMS Encryption:** Add canary/blue-green rollouts and KMS envelope encryption for EKS secrets (`encryption_config`).

> **Layer 5 Self-Test:** Can you explain in 30 seconds why we gated `enable_nat_gateway` and `enable_eks` in `terraform/variables.tf` and why `eks-dev/values.yaml` uses `ClusterIP` instead of `LoadBalancer`?

---

# Layer 6 – Project Demonstration, Ownership and Interview Confidence

## 1. 30-Second Project Introduction
> *"I built **CloudOps**, a GitOps application delivery platform on AWS. It takes a containerized Python Flask API through a GitHub Actions CI pipeline with pytest, Gitleaks secret scanning, and Trivy vulnerability scanning, publishes immutable images to Amazon ECR using keyless GitHub OIDC, and updates a separate GitOps Helm repository watched by ArgoCD for Kubernetes deployment, Prometheus/Grafana observability, and instant Git-revert rollbacks—backed by modular Terraform in `ap-south-1`."*

## 2. 2-Minute Project Explanation
> *"In CloudOps, I separated application code (`cloudops-app`) from Kubernetes deployment state (`cloudops-gitops`) to implement real GitOps.*
> *When code changes on a feature branch and opens a Pull Request, GitHub Actions runs unit tests (`pytest`), dependency checks (`pip check`), Gitleaks secret detection, and Trivy scans on both code and the hardened non-root Docker container. Every third-party Action is pinned to a verified commit SHA with minimal `contents: read` permissions.*
> *On merge to `main`, CI exchanges a short-lived GitHub OIDC token with AWS IAM—so zero permanent AWS keys live in GitHub—pushes an immutable `sha-xxxxxxx` image to Amazon ECR, and updates `values.yaml` in `cloudops-gitops`.*
> *ArgoCD pulls that Helm state into Kubernetes with `selfHeal` and `prune` enabled, running pods as non-root UID `10001` with a read-only root filesystem, `/health` and `/ready` probes, and Prometheus `/metrics` scraping. Terraform provisions the VPC, S3 remote state with native `.tflock` locking, ECR, OIDC role, and cost-gated EKS cluster, keeping local testing free on Kind and cloud demos under a dollar."*

## 3. 5-Minute Technical Project Walkthrough (Screen-Share Order)
1. **Minute 0:00–1:00 (Architecture):** Show `docs/architecture.md` Mermaid diagram and explain why `cloudops-app` and `cloudops-gitops` are separate Git repos.
2. **Minute 1:00–2:00 (App + Docker Security):** Open `cloudops-app/src/app.py` (`/health`, `/ready`, `/metrics`, JSON logging) and `Dockerfile` (non-root `10001`, OS upgrade, `pip`/`ensurepip` removal -> `0` Trivy CVEs).
3. **Minute 2:00–3:00 (CI + OIDC):** Walk through `cloudops-app/.github/workflows/ci.yml` (SHA pinning, Gitleaks, Trivy, conditional SonarQube, OIDC `id-token: write` ECR push -> GitOps commit).
4. **Minute 3:00–4:00 (Terraform & Cost Control):** Show `terraform/main.tf`, `bootstrap/main.tf` (`use_lockfile = true`), `modules/iam-oidc/main.tf` (`sub` branch lock), and `dev.tfvars` (`enable_eks = false`, `enable_nat_gateway = false`).
5. **Minute 4:00–5:00 (Helm, ArgoCD, Monitoring & Rollback):** Show `cloudops-gitops/helm/cloudops-app/templates/deployment.yaml` (`emptyDir` for Gunicorn under `readOnlyRootFilesystem`), `argocd/application-dev.yaml`, `monitoring/alerts/cloudops-alerts.yaml`, and explain Git-revert rollback.

## 4. GitHub Repository Presentation Checklist
- [ ] Both `cloudops-app` and `cloudops-gitops` pushed cleanly to GitHub (plus platform docs/Terraform repo).
- [ ] Clear `README.md` with architecture diagram, prerequisites, local run steps, and teardown steps.
- [ ] Clean commit history showing feature branches and PR merges (not one giant `"initial commit"`).
- [ ] Zero `.env`, `.tfstate`, `kubeconfig`, or AWS keys in any commit (`gitleaks git` clean).
- [ ] Visible green GitHub Actions workflow badge / passing PR checks once pushed.

## 5. Demonstration Sequence (What Works Today vs. After WSL/Cloud Setup)
**Can demonstrate right now locally (`$0.00`):**
1. `cd cloudops-app && .\.venv\Scripts\python.exe -m pytest -v` (6/6 passing).
2. `docker build -t cloudops-api:0.1.0 ./cloudops-app` -> `docker run -d -p 18080:8080 cloudops-api:0.1.0` -> curl `/`, `/health`, `/metrics`, `docker exec ... id`, `docker logs`.
3. `wsl bash scripts/verify.sh` (Gitleaks on both repos, Trivy FS/IaC scans, `terraform fmt`/`validate`, `helm lint`).

**Demonstrable right after enabling Docker WSL2 integration (Phases 6, 7, 9, 10) & GitHub/AWS login (Phases 4, 5, 8):**
4. `make kind-up` -> load image -> `helm upgrade --install` -> test `/health` on `http://127.0.0.1:8080`.
5. Install ArgoCD on Kind -> sync `cloudops-dev` -> demonstrate manual drift (`kubectl scale --replicas=1`) healed back to `2` -> demonstrate `git revert` rollback.
6. Deploy `monitoring/prometheus/values-kind.yaml` + `cloudops-alerts.yaml` -> view Grafana `cloudops-dashboard.json`.
7. Run approved `terraform plan`/`apply`, push `cloudops-app` to trigger OIDC ECR push, run short EKS demo, then `terraform destroy`.

## 6. How to Explain Your Personal Contribution
Focus on **ownership and engineering reasoning**:
- *"I designed the two-repo GitOps separation, defined the security boundaries (non-root UID 10001, `readOnlyRootFilesystem`, SHA-pinned Actions, GitHub OIDC scoped to `main`), wrote and validated the Flask metrics/health endpoints, structured the Terraform modules with cost-control booleans, and verified every local security/lint gate."*

## 7. Real Challenges & Solutions from This Project (Use These Exact Stories!)
1. **Challenge:** Trivy flagged `HIGH` CVE (`CVE-2025-47273` on `setuptools 70.3.0`) inside `python:3.12-slim` *even after* upgrading `setuptools` to `84.2.1`.
   - **Solution:** Investigated inside the container filesystem and discovered `pip`'s internal vendored CycloneDX SBOM (`pip/_vendor/bom.cdx.json`) and `ensurepip` bundled wheel were triggering the alert. Stripping `pip`, `setuptools`, and `/usr/local/lib/python3.12/ensurepip` after `pip install` reduced image CVEs to **0 HIGH/CRITICAL** and hardened the container.
2. **Challenge:** `gitleaks dir` reported a false positive secret inside `.venv/Lib/site-packages/setuptools/_distutils/msvccompiler.py`.
   - **Solution:** Switched scanning to `gitleaks git` (which scans Git-tracked files/commits only) and configured `trivy.yaml` `skip-dirs: [.venv, .git, .terraform]`.
3. **Challenge:** Laptop `C:` drive only had `17.91 GB` free while `D:` had `219.18 GB` free.
   - **Solution:** Installed Docker Desktop onto `D:\Docker\Docker` with `--wsl-default-data-root=D:\Docker\wsl` so container layers and Kind nodes don't crash Windows.

## 8. What You Learned
- Why GitOps separates `cloudops-app` from `cloudops-gitops` and uses pull-based reconciliation.
- How keyless GitHub OIDC replaces static AWS IAM keys.
- How Terraform `1.17.x` performs native S3 locking (`use_lockfile = true`) without DynamoDB.
- How Kubernetes liveness vs readiness probes, `readOnlyRootFilesystem`, and `emptyDir` mounts work together.
- How to control cloud costs proactively before running `terraform apply`.

## 9. How to Answer Questions When You Do Not Know the Answer
Never bluff in a DevOps interview. Use this 3-part formula:
1. **Acknowledge honestly:** *"I haven't implemented that exact feature in CloudOps yet..."*
2. **Connect to what you do know:** *"...in my project I handled the related layer by [state verified implementation], and conceptually I understand it works by..."*
3. **Explain how you'd verify:** *"...I would check the official docs / run `terraform plan` or `kubectl describe` in a local Kind cluster first before touching AWS."*

## 10. Distinguishing Your Own Work from AI-Assisted Work Honestly
Good interviewers respect honesty and test whether you *understand* what's in your repo:
- *"I used AI as a technical mentor and pair programmer to accelerate boilerplate (like Helm template scaffolding and Grafana JSON panels), while I reviewed every file, made the architectural/cost trade-offs (`ap-south-1`, gating EKS/NAT GW, two-repo separation), ran and debugged the tests/Trivy scans myself, and can trace, modify, and troubleshoot every line independently."*

---

## 25 Technical Interview Questions & Detailed Answers

1. **What is GitOps, and how does ArgoCD implement it in your project?**
   - *A:* GitOps uses Git as the single source of truth for infrastructure/deployment state. Instead of CI pushing `kubectl apply`, `cloudops-app` CI updates `cloudops-gitops`, and ArgoCD (`argocd/application-dev.yaml`) continuously pulls and reconciles Kubernetes with `selfHeal: true` and `prune: true`.
2. **Why did you keep `cloudops-app` and `cloudops-gitops` as separate Git repositories?**
   - *A:* To prevent CI build loops when updating image tags, separate developer permissions from deployment approvals, and keep `cloudops-gitops` history as a clean release log for `git revert`.
3. **How does `src/app.py` expose metrics for Prometheus without breaking unit tests?**
   - *A:* `create_app()` creates a fresh `prometheus_client.CollectorRegistry()` per app instance, avoiding `Duplicated timeseries` collisions across multiple test fixtures, and exposes `http_requests_total`, `http_request_duration_seconds`, and `cloudops_app_up` at `/metrics`.
4. **Why does your Flask app emit JSON logs to `stdout` instead of writing a `.log` file?**
   - *A:* Container filesystems are ephemeral; writing JSON to `stdout` lets `docker logs`, Kubernetes, and Fluent Bit/CloudWatch Logs collect structured fields (`status`, `duration_ms`, `path`) without managing log rotation inside the container.
5. **What is the difference between Gunicorn (`src.app:app`) and Flask's `app.run()`?**
   - *A:* Flask's built-in server is single-process for local debugging. Gunicorn is a production multi-worker WSGI server (`--workers 2 --threads 4`) used inside our Linux container.
6. **Why did you run the container as `USER 10001:10001` on port `8080`?**
   - *A:* Ports `< 1024` (like `80`) require root privileges; binding to `8080` lets `appuser` (`10001`) run without root, matching Helm's `runAsNonRoot: true`.
7. **Why did you strip `pip`, `setuptools`, and `ensurepip` inside the `Dockerfile`?**
   - *A:* Removing package managers shrinks the attack surface and eliminated a `HIGH` CVE (`CVE-2025-47273`) reported by Trivy from `pip`'s bundled metadata/wheel.
8. **How does `.dockerignore` improve Docker builds?**
   - *A:* It prevents `.git/`, `.venv/`, `tests/`, and `.env*` from being sent to the Docker daemon, speeding up context transfer and preventing secrets from entering layers.
9. **Why are all GitHub Actions in `ci.yml` pinned to 40-character commit SHAs?**
   - *A:* Mutable tags (`@v4`) can be moved if a third-party action repo is compromised. Full commit SHAs guarantee immutable, tamper-resistant workflow execution.
10. **What does `permissions: contents: read` at the top of `ci.yml` do?**
    - *A:* Enforces least privilege on `GITHUB_TOKEN` across all jobs; only `publish-ecr-and-gitops` adds `id-token: write` to request an OIDC JWT.
11. **How does GitHub OIDC authenticate to AWS without access keys?**
    - *A:* GitHub issues a short-lived signed JWT (`id-token: write`), and `aws-actions/configure-aws-credentials` exchanges it via `sts:AssumeRoleWithWebIdentity` for temporary STS credentials scoped to `repo:<owner>/cloudops-app:ref:refs/heads/main`.
12. **Why is `image_tag_mutability = "IMMUTABLE"` important in Amazon ECR?**
    - *A:* It blocks overwriting existing tags (like `sha-a1b2c3d`), ensuring deployed pods always match the exact image digest scanned by Trivy.
13. **How does Terraform `1.17.2` perform S3 remote state locking without DynamoDB?**
    - *A:* Using `use_lockfile = true` in `backend "s3"`, Terraform writes an atomic `<key>.tflock` file in S3 via conditional writes, replacing the deprecated `dynamodb_table` parameter.
14. **Why is there a separate `terraform/bootstrap/` directory?**
    - *A:* Terraform cannot store state in an S3 bucket before that bucket exists; `bootstrap/` creates the versioned, encrypted, `prevent_destroy` S3 bucket once first.
15. **How does your VPC module isolate EKS worker nodes while keeping costs low?**
    - *A:* Worker nodes run in private subnets (`map_public_ip_on_launch = false`), a free S3 Gateway Endpoint handles S3/ECR layer traffic, and the single NAT Gateway is toggled off (`enable_nat_gateway = false`) except during active EKS demos.
16. **What is the difference between `livenessProbe` (`/health`) and `readinessProbe` (`/ready`)?**
    - *A:* `/health` tells kubelet when to restart a deadlocked container; `/ready` tells Kubernetes Service endpoints whether the pod can receive traffic without restarting it.
17. **Why did `deployment.yaml` mount `emptyDir` at `/tmp` and `/home/appuser/.gunicorn`?**
    - *A:* Because `containerSecurityContext.readOnlyRootFilesystem: true` makes the container filesystem read-only, so Gunicorn needs writable ephemeral directories for its control socket and temp files.
18. **What does `automountServiceAccountToken: false` protect against?**
    - *A:* Since our Flask API doesn't call the Kubernetes API, disabling token automounting prevents an attacker who compromises the pod from reading a Kubernetes API token from `/var/run/secrets`.
19. **What do `prune: true` and `selfHeal: true` mean in ArgoCD?**
    - *A:* `prune: true` deletes Kubernetes resources removed from Git; `selfHeal: true` automatically reverts manual `kubectl` changes that drift from Git.
20. **How does `Helm` share one template across Kind (`dev`) and AWS EKS (`eks-dev`)?**
    - *A:* Shared templates in `helm/cloudops-app/templates/` read environment-specific overrides from `environments/dev/values.yaml` (`NodePort`) vs `environments/eks-dev/values.yaml` (`ClusterIP` + ECR URL).
21. **How does Prometheus discover and scrape `cloudops-app` pods?**
    - *A:* Pods carry `prometheus.io/scrape: "true"`, `path: "/metrics"`, `port: "8080"` annotations, and `values-kind.yaml` configures `kubernetes_sd_configs` (`role: pod`) with relabeling to scrape matching pods in `cloudops-dev`.
22. **Why do you use `Counter` (`http_requests_total`) and `Histogram` (`http_request_duration_seconds`) in Prometheus?**
    - *A:* `Counter` tracks cumulative requests/errors so PromQL `rate()` computes requests/sec and error ratios; `Histogram` tracks bucketed latencies so `histogram_quantile(0.95, ...)` computes p95 response time.
23. **How are EKS logs handled and cost-controlled in `terraform/modules/eks/main.tf`?**
    - *A:* Control-plane logs (`api`, `audit`, `authenticator`) and app log group `/aws/cloudops/.../application` have `retention_in_days = 7`, and nodes attach `CloudWatchAgentServerPolicy`.
24. **Why is `Kind` used alongside `EKS` instead of developing directly on EKS?**
    - *A:* Kind runs Kubernetes locally in Docker for `\$0.00`, letting us test Helm charts, probes, ArgoCD, and Prometheus before paying `\$0.10/hr` + EC2 fees for short EKS demos.
25. **Why does `terraform/modules/eks/variables.tf` default `allowed_api_cidrs` to `["127.0.0.1/32"]` instead of `["0.0.0.0/0"]`?**
    - *A:* Leaving `0.0.0.0/0` exposes the Kubernetes API endpoint to the whole internet and fails Trivy `AWS-0041` (`CRITICAL`). Overriding with your `/32` IP at demo time restricts access strictly to your workstation.

---

## 15 Scenario-Based Interview Questions & Detailed Answers

1. **A developer merges a PR, `pytest` passes, but Trivy fails the `docker-build-and-scan` job with a CRITICAL CVE in a Debian library. What do you do?**
   - *A:* The pipeline rightly blocks ECR push (`exit-code: "1"`). I inspect Trivy's `Installed Version` vs `Fixed Version`, add/re-run `apt-get upgrade` or bump the base image in `Dockerfile`, rebuild, verify `0` CRITICAL/HIGH CVEs locally, and merge the fix PR.
2. **Someone forked your `cloudops-app` repo, edited `ci.yml` in a PR to print AWS credentials, and opened a PR against `main`. Can they steal your AWS ECR access?**
   - *A:* No. First, `publish-ecr-and-gitops` only runs when `github.event_name == 'push' && github.ref == 'refs/heads/main'`. Second, even if triggered, AWS IAM's OIDC trust policy (`modules/iam-oidc/main.tf`) enforces `sub == repo:<owner>/cloudops-app:ref:refs/heads/main`, so PR refs are rejected by AWS STS.
3. **A teammate manually runs `kubectl scale deployment cloudops-app --replicas=5 -n cloudops-dev` during testing. What happens in your ArgoCD setup?**
   - *A:* ArgoCD detects drift (`OutOfSync`) because `cloudops-gitops` specifies `replicaCount: 2`. With `selfHeal: true` in `application-dev.yaml`, ArgoCD automatically scales it back to `2` replicas to match Git.
4. **A newly deployed image tag starts returning `503` on `/health` and `/ready`. Does user traffic go down completely?**
   - *A:* No. During a rolling update, Kubernetes checks `readinessProbe` (`/ready`) before routing traffic to new pods. Because new pods fail `/ready`, the Service keeps routing traffic to existing healthy pods from the previous ReplicaSet while alerting via `CloudOpsPodDown` / ArgoCD `Degraded`.
5. **You want to roll back a broken release in `cloudops-dev` when ArgoCD manages the cluster. Should you run `helm rollback` or `git revert`?**
   - *A:* `git revert` in `cloudops-gitops`. If you run `helm rollback` manually, ArgoCD (`selfHeal: true`) sees drift from Git and immediately re-applies the broken commit!
6. **You run `terraform apply` on `terraform/` while a teammate also runs `terraform apply`. What prevents state corruption?**
   - *A:* `use_lockfile = true` in `backend "s3"` creates an atomic `.tflock` file in S3. The second `terraform apply` fails cleanly with `Error acquiring the state lock` rather than overwriting state.
7. **After finishing the Phase 8 EKS demo, `terraform destroy` fails on `terraform/bootstrap/`. Why, and what do you check first?**
   - *A:* `bootstrap/main.tf` has `prevent_destroy = true` on the S3 state bucket. First, verify `terraform state list` in the main `terraform/` stack is completely empty so no EKS/NAT Gateway remains running; only then remove `prevent_destroy` if you truly want to delete the state bucket too.
8. **Prometheus is scraping pods, but your Grafana panel `HTTP Error Rate (4xx / 5xx)` shows nothing even though traffic is arriving. Why?**
   - *A:* Prometheus `Counter` time series (`http_requests_total{status="500"}`) are only created lazily once at least one `4xx`/`5xx` response actually occurs! Sending a test request to a non-existent path (`/bad-url`) generates a `404` series immediately.
9. **Your EKS cluster provisioned cleanly, `kubectl get nodes` works, yet pods stay in `ImagePullBackOff` when pulling from ECR. What are your top 3 checks?**
   - *A:* (1) `kubectl describe pod` to verify the exact ECR URL and tag in `eks-dev/values.yaml` (making sure placeholder `<aws-account-id>` was replaced); (2) Check that the EKS node IAM role has `AmazonEC2ContainerRegistryReadOnly`; (3) Check that private subnets have outbound path to ECR (`enable_nat_gateway = true` or ECR VPC endpoints).
10. **A container works via `docker run cloudops-api:0.1.0` on your laptop, but crashes with `Read-only file system` in Kubernetes. Why?**
    - *A:* `helm/cloudops-app/values.yaml` enforces `readOnlyRootFilesystem: true`, whereas plain `docker run` leaves root FS writable. Gunicorn writes `/home/appuser/.gunicorn/gunicorn.ctl`, which requires the `emptyDir` volume mounts defined in `deployment.yaml`.
11. **Your laptop `C:` drive only has 17 GB free before creating a multi-node Kind cluster and Prometheus stack. How do you prevent disk exhaustion?**
    - *A:* Install Docker Desktop and its WSL2 data disk (`--wsl-default-data-root=D:\Docker\wsl`) on `D:` (219 GB free), keep base images slim, and prune unused Docker cache (`docker system prune`).
12. **A junior engineer wants to push an urgent hotfix directly to `main` and skip `trivy-action` because "it's just a 1-line Python edit." How do you handle it?**
    - *A:* Keep CI gates enabled (`pytest`, Gitleaks, Trivy FS/image take ~1–2 minutes). A 1-line edit can still introduce a secret or broken syntax; emergency fixes still flow through a fast hotfix PR so production never loses verification.
13. **`kubectl get pods` shows `Pending` after deploying `kube-prometheus-stack` on a 2-node `t3.small` EKS cluster. Why?**
    - *A:* `t3.small` only has 2 GiB RAM and an AWS VPC CNI limit of 11 pods per node (`kube-system` + ArgoCD + Prometheus + Grafana + `cloudops-app` exceed capacity). Use `t3.medium` (`4 GiB`, 17 pods/node) and tuned resource requests (`values-kind.yaml`).
14. **You suspect an AWS IAM policy change broke CI ECR pushes, and a teammate suggests attaching `AdministratorAccess` to the OIDC role temporarily. What do you do?**
    - *A:* Refuse `AdministratorAccess`. Check the exact denied `ecr:*` action in CloudWatch/CloudTrail or GitHub Actions logs and add only that minimum action scoped to `var.ecr_repository_arn`.
15. **Your manager asks how much this CloudOps platform costs per month if left running vs used for short demos.**
    - *A:* Leaving EKS + 2× `t3.medium` + 1 NAT GW running 24/7 in `ap-south-1` costs `~$179/month` (plus EBS/logs). Using our cost-controlled setup—local Kind for dev (`$0`), S3 + ECR idle (`< $0.10/mo`), and a 2-hour EKS demo followed by `terraform destroy`—keeps total cloud spend under `\$1`.

---

## 10 HR Questions About This Project

1. **Tell me about this project in simple terms.**
   - *Tip:* Use the 30-second pitch in Layer 6 Section 1—connect business value (safe, fast, automated releases) before listing tools.
2. **Why did you choose a DevOps/GitOps project instead of a simple CRUD app?**
   - *A:* Anyone can write a Flask app, but real companies struggle with secure testing, reproducible environments, zero-secret CI/CD, observability, and safe rollbacks—this project demonstrates the full delivery lifecycle.
3. **What was the hardest bug or challenge you faced while building CloudOps?**
   - *A:* Diagnosing the Trivy `CVE-2025-47273` finding inside `python:3.12-slim` caused by `pip`'s vendored SBOM/ensurepip wheel, and fixing it cleanly without ignoring CVEs blindly.
4. **How did you ensure you didn't waste money on AWS while learning?**
   - *A:* I ran Python, Docker, security scans, and Terraform validation locally first, planned local Kubernetes on Kind (`$0`), put `enable_eks` and `enable_nat_gateway` behind Terraform false defaults, and documented teardown checklists.
5. **What parts of the project are fully tested vs. still in progress?**
   - *A:* Be 100% honest: Flask unit tests, hardened Docker build/runtime/Trivy scans, Gitleaks, offline Terraform validation, and Helm linting/Trivy checks are verified; live Kind/ArgoCD/Prometheus runtime and the short AWS EKS demo are staged and ready to run once Docker WSL integration and cloud auth are enabled.
6. **Did you work alone, and how did you use AI tools responsibly?**
   - *A:* I used AI as a technical mentor while reviewing every file, fixing real Trivy/Gitleaks/line-ending issues myself, and insisting on understanding every config and failure mode.
7. **If you joined our team tomorrow, what part of this project applies most directly to Day 1 work?**
   - *A:* Reading CI logs, diagnosing failing Docker builds or Kubernetes probes (`describe pod`, `logs --previous`), reviewing Terraform plans safely, and following PR/GitOps workflows.
8. **How do you handle mistakes or breaking something in a shared environment?**
   - *A:* Own it immediately, stop further changes, roll back safely (`git revert` in GitOps), verify service health, and document a preventive guardrail (like adding a lint/Trivy check).
9. **Why should we hire a fresher like you for a junior DevOps/Cloud role?**
   - *A:* Because I don't just memorize tool names—I build with security (`non-root`, `OIDC`, `IMMUTABLE` tags), cost awareness (`$0` local first), and systematic root-cause troubleshooting.
10. **What would you improve next in CloudOps if you had two more weeks?**
    - *A:* Push both repos to GitHub to run live OIDC ECR pipelines, execute the live Kind ArgoCD/Prometheus + failure simulation, run the short EKS demo, and add ArgoCD `ApplicationSet` + AWS Secrets Manager integration.

---

## 10 Senior DevOps Code-Review Questions (And How to Answer Them)

1. **"Why did you disable `automountServiceAccountToken` in `deployment.yaml`?"** -> Because `cloudops-api` never calls the Kubernetes API, disabling token automounting reduces blast radius if the container is compromised.
2. **"Why are there `#trivy:ignore` comments in `bootstrap/main.tf`, `modules/vpc/main.tf`, and `modules/eks/main.tf`?"** -> Each ignore is narrowly scoped and explicitly justified: SSE-S3 `AES256` avoids `$1/mo` KMS CMK cost for a learning bucket; VPC egress is restricted to port `443` only; EKS public API access is restricted to caller `/32` IP because there is no VPN/bastion.
3. **"Why is `force_delete = true` set in `modules/ecr/variables.tf` while `prevent_destroy = true` is set in `bootstrap/main.tf`?"** -> Demo ECR repositories contain disposable images that should clean up easily during teardown, whereas the Terraform S3 state bucket must never be deleted while cloud resources still exist in state.
4. **"In `ci.yml`, why does `docker-build-and-scan` rebuild in `publish-ecr-and-gitops` instead of sharing the tar?"** -> Currently `publish-ecr-and-gitops` runs a fresh build directly before `docker push` (simple and fast for a 200 MB Python image); as an improvement, we could build once, push to ECR, and scan by digest, or pass an OCI artifact between jobs.
5. **"Why did you use `sed -i` in `ci.yml` to update `environments/eks-dev/values.yaml`?"** -> It's lightweight for a single `tag:` key; for multi-service production pipelines, `yq` is safer so nested `tag:` keys elsewhere in YAML cannot collide.
6. **"Why does `Dockerfile` use `python -m pip uninstall -y pip setuptools` instead of a multi-stage build?"** -> Single-stage + stripping `pip`/`setuptools`/`ensurepip` keeps the `Dockerfile` beginner-readable while removing `pip`'s vulnerable vendored SBOM; a multi-stage build copying `/opt/venv` is an equally valid future refactor.
7. **"In `argocd/project.yaml`, why is `sourceRepos` set to `'*'`?"** -> As a local/dev starter template before pushing to a specific GitHub username; before production use, restrict `sourceRepos` strictly to `https://github.com/<your-username>/cloudops-gitops.git`.
8. **"Why did you pick `t3.medium` instead of `t3.small` for EKS nodes?"** -> `t3.small` caps at 11 pods per node due to ENI IP limits and has 2 GiB RAM, which fills quickly once CoreDNS, kube-proxy, AWS CNI, ArgoCD, and Prometheus run together.
9. **"Why did you put `CollectorRegistry()` inside `create_app()` instead of using Prometheus's default global registry?"** -> Global registries throw `Duplicated timeseries` errors whenever pytest instantiates `create_app()` across multiple test cases.
10. **"Why is `monitoring/alerts/cloudops-alerts.yaml` using `clamp_min(..., 0.001)` in `CloudOpsHighErrorRate`?"** -> To prevent division-by-zero (`NaN`) during idle periods when total request rate is `0`.

---

## Professional Project Readiness Checklist

Mark each item **only when you can do it without reading notes**:
- [ ] I can draw the full two-repo GitOps architecture (`cloudops-app` -> ECR -> `cloudops-gitops` -> ArgoCD -> K8s) from memory.
- [ ] I can explain what each major tool does and what breaks if it is removed.
- [ ] I can open `src/app.py`, `Dockerfile`, `.github/workflows/ci.yml`, `terraform/main.tf`, `deployment.yaml`, and `application-dev.yaml` and explain every block.
- [ ] I can run `pytest -v`, `docker build/run`, and `bash scripts/verify.sh` on my laptop.
- [ ] I can read GitHub Actions, Docker, Trivy, Gitleaks, and `kubectl describe/logs` output to find root causes.
- [ ] I can troubleshoot `ImagePullBackOff`, `CrashLoopBackOff`, `Pending` pods, `OutOfSync`, Terraform lock errors, and OIDC errors safely.
- [ ] I can defend my design & cost decisions (`ap-south-1`, Kind first, gated EKS/NAT GW, OIDC, two repos).
- [ ] I can present my GitHub repositories cleanly with zero secrets committed.
- [ ] I can explain my personal contribution and AI-assisted work honestly and confidently.

---

# 7-Day Structured Learning Plan

## Day 1: Architecture Understanding
- **Topics to study:** CI vs CD, Push vs Pull (GitOps), two-repo separation, end-to-end flow from PR to Kubernetes & monitoring.
- **Actual files to inspect:** `docs/architecture.md`, `docs/learning-notes/phase-0.md`, `docs/PROJECT-UNDERSTANDING-GUIDE.md` (Layer 1).
- **Practical tasks:** Draw the architecture diagram on paper from memory; trace what happens if unit tests fail vs if ArgoCD detects drift.
- **Questions without notes:** Why separate `cloudops-app` and `cloudops-gitops`? What happens if `trivy` fails on `main`?
- **Checklist:** [ ] Drew diagram from memory [ ] Explained all 8 flow steps aloud [ ] Answered both questions cleanly.

## Day 2: Tool Understanding
- **Topics to study:** Docker vs VM, Terraform state & locking, AWS IAM + OIDC vs static keys, Kubernetes + Helm + Kind + EKS, ArgoCD, Prometheus/Grafana, CloudWatch, Trivy/Gitleaks.
- **Actual files to inspect:** `docs/decisions.md`, `docs/learning-notes/phase-2.md`, `phase-4.md`, `phase-5.md`.
- **Practical tasks:** Verify all installed versions in WSL2 (`terraform version`, `kubectl version --client`, `helm version`, `kind version`, `trivy --version`, `gitleaks version`).
- **Questions without notes:** Why GitHub Actions instead of Jenkins? Why OIDC instead of IAM user keys? Why S3 `use_lockfile = true` instead of DynamoDB?
- **Checklist:** [ ] Verified tool versions [ ] Explained every tool's role & alternative without memorised textbook lines.

## Day 3: Implementation Understanding
- **Topics to study:** Flask app factory & metrics, non-root Dockerfile hardening, SHA-pinned CI YAML, Terraform modules, Helm templating, monitoring configs.
- **Actual files to inspect:** `cloudops-app/src/app.py`, `cloudops-app/tests/test_app.py`, `cloudops-app/Dockerfile`, `cloudops-app/.github/workflows/ci.yml`, `terraform/main.tf`, `terraform/modules/*`, `cloudops-gitops/helm/cloudops-app/templates/deployment.yaml`, `monitoring/prometheus/values-kind.yaml`.
- **Practical tasks:** Run `pytest -v`, build & run `cloudops-api:0.1.0`, inspect `docker exec ... id` and `docker logs`, run `bash scripts/verify.sh`.
- **Questions without notes:** Why does `deployment.yaml` mount `emptyDir` at `/home/appuser/.gunicorn`? Why does `src/app.py` exclude `/metrics` from `http_requests_total`?
- **Checklist:** [ ] Ran pytest + Docker container + `verify.sh` [ ] Explained every key section of all 6 core files.

## Day 4: Troubleshooting Practice
- **Topics to study:** Reading CI logs, Trivy CVE triage, Gitleaks false positives vs real leaks, K8s pod states (`Pending`, `ImagePullBackOff`, `CrashLoopBackOff`), probes, Terraform locks, ArgoCD drift.
- **Actual files to inspect:** Layer 4 of this guide, `scripts/verify.sh`, `cloudops-app/trivy.yaml`, `cloudops-gitops/argocd/application-dev.yaml`.
- **Practical tasks:** Break a unit test intentionally (locally, without committing) and watch `pytest -v` fail; test `APP_HEALTHY=false` in `docker run -e APP_HEALTHY=false` and inspect `/health` returning `503`; enable Docker Desktop WSL integration and test Kind if ready.
- **Questions without notes:** How do you tell `ImagePullBackOff` from `CrashLoopBackOff`? Why must you `git revert` instead of `helm rollback` when ArgoCD `selfHeal` is active?
- **Checklist:** [ ] Practiced failure diagnosis [ ] Reviewed all 26 scenarios [ ] Know safe vs destructive commands.

## Day 5: Technical Decisions & Cost Control
- **Topics to study:** Trade-offs (Jenkins vs Actions, slim vs alpine, EKS vs Kind, ClusterIP vs ALB), AWS `ap-south-1` cost model and teardown safety.
- **Actual files to inspect:** `docs/decisions.md`, `terraform/variables.tf`, `terraform/environments/dev/dev.tfvars`, `terraform/bootstrap/main.tf`, `cloudops-gitops/environments/eks-dev/values.yaml`.
- **Practical tasks:** Calculate hourly and 2-hour EKS demo costs (`$0.10` control plane + `2 × $0.0448` nodes + `$0.056` temp NAT GW); inspect `prevent_destroy` in `bootstrap/main.tf`.
- **Questions without notes:** How would you scale CloudOps to 200 microservices? How does CloudOps avoid `$179/month` surprise AWS bills?
- **Checklist:** [ ] Explained all 12 design decisions [ ] Can quote cost numbers and teardown order accurately.

## Day 6: Project Demonstration Practice
- **Topics to study:** 30-sec intro, 2-min overview, 5-min code walkthrough, live demo flow, honest ownership & AI disclosure.
- **Actual files to inspect:** Layer 6 Sections 1–10, `cloudops-app/README.md`, `cloudops-gitops/README.md`, `Makefile`.
- **Practical tasks:** Record yourself doing the 2-minute explanation and 5-minute screen-share walkthrough; check Git status (`git status`, `gitleaks git`) across both repos.
- **Questions without notes:** Deliver the 30-second and 2-minute pitches smoothly without reading the screen.
- **Checklist:** [ ] Timed 30s/2m/5m pitches [ ] Practiced explaining real challenges (`setuptools` SBOM CVE, `.venv` Gitleaks, `D:` disk setup).

## Day 7: Mock HR and Technical Interview
- **Topics to study:** All 25 technical Q&As, 15 scenario Q&As, 10 HR Q&As, 10 senior code-review questions.
- **Actual files to inspect:** Layer 6 Q&A banks and the **Professional Project Readiness Checklist**.
- **Practical tasks:** Have a friend (or practice aloud) ask 10 random questions across technical, scenario, code-review, and HR categories; practice the 3-step "I don't know" answer formula.
- **Questions without notes:** Complete the full **Professional Project Readiness Checklist** honestly—mark anything weak and revisit that Day's files before real interviews.
- **Checklist:** [ ] Completed mock technical + HR interview [ ] Verified all Readiness Checklist items [ ] Confident and interview-ready!
