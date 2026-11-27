# Phase 0 Learning Notes – Planning & Environment Validation

## 1. What We Built
In Phase 0, we did **not** write application code or create any AWS cloud resources yet. Instead, we performed a professional DevOps discovery and planning step:
1. Inspected the local Windows and Ubuntu WSL2 environment, disk space, and installed CLI tools.
2. Verified current stable, compatible versions of all DevOps tools we will use.
3. Designed the end-to-end GitOps architecture (`docs/architecture.md`) and documented key engineering decisions (`docs/decisions.md`).
4. Estimated AWS costs in `ap-south-1` and set strict guardrails before spending a single dollar.

## 2. Why We Built It
In real engineering teams, jumping straight into writing Terraform or Dockerfiles without checking your environment and architecture leads to:
- Version mismatches (e.g., `kubectl` incompatible with EKS, or old Terraform syntax).
- Surprise AWS bills (e.g., forgetting a NAT Gateway or EKS cluster running overnight).
- Broken GitOps setups (e.g., putting app code and Kubernetes deployment tags in one repo).
- Running out of disk space mid-project when pulling Docker and Kubernetes images.

## 3. How It Works
- **Two-Repo GitOps Pattern:** `cloudops-app` holds code, tests, Dockerfile, and CI. `cloudops-gitops` holds Helm charts, environment values, and ArgoCD manifests. CI never logs into Kubernetes directly; it only pushes an image to ECR and updates an image tag in `cloudops-gitops`. ArgoCD pulls that change into the cluster.
- **Local-First Validation:** We run containers and Kubernetes locally using Docker + **Kind** (Kubernetes in Docker) for free before spinning up AWS EKS for a short demonstration.
- **Environment Audit Results (Observed):**
  - **Installed:** Git (`2.56.1` Windows / `2.53.0` WSL), Python (`3.10.11` Windows / `3.14.4` WSL), AWS CLI (`2.36.4` Windows), VS Code (`1.147.0`), Ubuntu WSL2.
  - **Missing (to install with approval):** Docker Desktop (with WSL2 integration), Terraform (`1.17.2`), `kubectl` (`v1.37.2`), `helm` (`v4.3.2`), `kind` (`v0.33.0`), and optionally AWS CLI inside WSL2 + GitHub CLI (`gh`).
  - **AWS Status:** Region is not configured yet (`none`), and AWS STS credentials are not active yet.
  - **Disk Warning:** Drive `C:` has only **17.91 GB free**, whereas Drive `D:` has **219.18 GB free**.

## 4. Important Commands
These read-only commands help you verify any DevOps workstation before starting work:

```powershell
# Check Windows disk space
Get-PSDrive -PSProvider FileSystem

# Check WSL distributions and version (must be WSL 2 for Docker/Kind)
wsl -l -v

# Verify AWS CLI authentication WITHOUT printing secret keys
aws configure get region
aws sts get-caller-identity --output json
```

```bash
# Inside Ubuntu WSL: check Linux disk space and tool versions
df -h /
git --version
python3 --version
docker --version
terraform version
kubectl version --client
helm version --short
kind version
```

## 5. Common Errors & How We Fixed Them
1. **Error:** `C:` drive has only `17.91 GB` free. Docker images and Kind node images can easily consume 10–15 GB and fill `C:`, crashing Windows/WSL.
   - **Fix:** Plan ahead to store Docker Desktop's virtual disk (`vhdx`) on `D:` (which has `219 GB` free) and use lightweight base images (`python:3.12-slim`).
2. **Error:** `aws sts get-caller-identity` failed (`NOT AVAILABLE OR EXPIRED`) and `aws configure get region` returned `none`.
   - **Fix:** We caught this early before Phase 4! Before we touch AWS, we will configure a non-root IAM user / SSO profile for `ap-south-1`.
3. **Error:** Missing `docker`, `terraform`, `kubectl`, `helm`, and `kind` in both Windows and Ubuntu WSL2.
   - **Fix:** Listed exact pinned versions to install cleanly inside WSL2 (plus Docker Desktop on Windows with WSL2 backend enabled) once approved.

## 6. Five Interview Questions and Answers

**Q1: Why do we separate the application repository (`cloudops-app`) from the GitOps repository (`cloudops-gitops`)?**
- **A:** Separating them prevents CI infinite loops (updating a deployment tag doesn't re-build app code), enforces least privilege (developers don't need direct access to deployment configs), and keeps release history clean so `git revert` rolls back deployments without reverting source code.

**Q2: What is GitOps, and how is it different from traditional CI/CD push deployments?**
- **A:** In traditional push CI/CD, GitHub Actions or Jenkins holds cluster credentials and runs `kubectl apply` / `helm upgrade` directly. In GitOps (pull model), CI only builds and pushes the image and updates a Git repo; an in-cluster agent like ArgoCD continuously pulls and reconciles the cluster to match Git, detecting and fixing manual configuration drift.

**Q3: Why should you never store long-lived AWS Access Keys in GitHub Actions Secrets?**
- **A:** Static keys do not expire automatically; if leaked in logs or compromised, attackers gain persistent AWS access. Using **GitHub OIDC**, GitHub issues a short-lived signed JWT token per workflow run that AWS IAM exchanges for temporary credentials scoped strictly to one repository and branch.

**Q4: What is the biggest hidden AWS cost for beginner Kubernetes/EKS labs, and how do we control it?**
- **A:** Leaving the EKS control plane (`$0.10/hr` = `~$73/mo`), NAT Gateways (`~$0.056/hr` + data fees = `~$41/mo` each), and Elastic Load Balancers running 24/7. We control cost by developing locally on Kind (`$0`), provisioning EKS only for short demos in `ap-south-1`, toggling NAT Gateway only when needed, and running verified teardown immediately afterward.

**Q5: Why does Terraform use remote state with locking (e.g., S3 + native lockfile) instead of local `terraform.tfstate`?**
- **A:** A local state file can't be shared safely by a team or CI runner, contains sensitive resource metadata, and risks corruption if two people run `terraform apply` simultaneously. Remote state in encrypted, versioned S3 with locking ensures only one apply runs at a time and prevents state loss.

## 7. What I Should Remember
- Always validate tools, versions, disk space, and cloud credentials **before** writing code.
- Never commit `.tfstate`, `.env`, `kubeconfig`, or AWS credentials to Git.
- Local **Docker + Kind** lets you build and test 80% of a Kubernetes/GitOps platform for **\$0.00**.
- **WSL2** is where Linux DevOps CLIs (`terraform`, `kubectl`, `helm`, `kind`) work most smoothly on Windows.
