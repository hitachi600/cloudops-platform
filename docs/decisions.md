# Architecture & Engineering Decisions (ADRs)

## ADR-001: Separate `cloudops-app` and `cloudops-gitops` Git Repositories
- **Status:** Accepted
- **Context:** Beginners often place Kubernetes manifests inside the same repository as application code. That causes CI loops when CI commits new image tags, mixes code history with release history, and weakens access control.
- **Decision:** Keep `cloudops-app/` and `cloudops-gitops/` as two distinct Git repositories inside the local workspace, while keeping platform-level Terraform (`terraform/`), local Kind/monitoring configs (`kubernetes/local/`, `monitoring/`), scripts (`scripts/`), and learning docs (`docs/`) cleanly organized alongside them.
- **Deviation from Sample Structure:** Instead of putting `app/` and `kubernetes/helm/` + `kubernetes/argocd/` inside one Git repository, `cloudops-app/` holds the app + `.github/workflows/ci.yml` + `security/`, and `cloudops-gitops/` holds `helm/` + `argocd/` + `environments/`. This fulfills the strict requirement to avoid a confusing monorepo.

## ADR-002: Pinned, Verified Tool Versions (Checked Nov 2026)
- **Status:** Accepted
- **Context:** Blindly installing unpinned "latest" versions breaks reproducibility across Windows, WSL2, and GitHub Actions runners.
- **Decision:** Standardize on the following compatible versions:

| Tool | Selected / Pinned Version | Notes |
| :--- | :--- | :--- |
| **OS / Shell** | Windows 11 + Ubuntu WSL2 | Linux tools (`docker`, `terraform`, `kubectl`, `helm`, `kind`) should run inside WSL2 for native Linux compatibility. |
| **Git** | `2.56.1` (Windows) / `2.53.0` (WSL) | Installed and verified. |
| **Python** | `3.10.11` (Windows) / `3.14.4` (WSL) | Container runtime will pin `python:3.12-slim` (LTS-stable image compatibility with Flask & Prometheus client). |
| **AWS CLI** | `2.36.4` (Windows) | Installed on Windows; recommended in WSL2 as well for bash scripts. |
| **Terraform** | `1.17.2` (pinned `~> 1.17.0`) | Latest verified patch in the 1.17.x line (Nov 2026); supports S3 native state locking. |
| **Kubernetes / EKS** | `1.36` or `1.37` | Standard EKS support without extended-support surcharge (\$0.60/hr). |
| **kubectl** | `v1.37.2` (or `v1.36.x` matching cluster) | Within +/- 1 minor version of EKS and Kind. |
| **Helm** | `v4.3.2` (or `v3.x` if chart compatibility tested) | Helm v4.3.2 is current stable (uses Server-Side Apply by default). |
| **Kind** | `v0.33.0` | Defaults to Kubernetes `v1.37.0`. |
| **ArgoCD** | `v3.6.3` | Active stable release line. |
| **Trivy** | `v0.76.2` | Filesystem & container image vulnerability scanner. |
| **Gitleaks** | `v8.30.1` | Secret scanner in CI. |

## ADR-003: AWS Region (`ap-south-1`) and Cost-Control Architecture
- **Status:** Accepted
- **Context:** Cloud learners often incur surprise bills from NAT Gateways (~\$41/mo each), EKS control planes (~\$73/mo), Load Balancers, and forgotten EC2 nodes.
- **Decision:**
  1. **Region:** `ap-south-1` (Mumbai) for low latency from India and competitive pricing.
  2. **Local-First Development:** Build and test Flask, Docker, Kind, Helm, ArgoCD, Prometheus, and Grafana locally for \$0.00 before provisioning EKS.
  3. **Short-Lived EKS Demo:** Provision EKS only in Phase 8 for ~1–2 hours, then immediately run a verified teardown of compute and networking resources (keeping the S3 state bucket only until cleanup is confirmed).
  4. **Controlled NAT Gateway:** Parameterize `enable_nat_gateway` in Terraform so a single NAT Gateway is only created during the active EKS demo window (~$\$0.056$/hr) rather than running 24/7.
  5. **Node Sizing:** Use 2× `t3.medium` ($\$0.0448$/hr each in `ap-south-1`) or 2× `t3.small` ($\$0.0224$/hr each) depending on pod capacity needed for ArgoCD + app + metrics. Total 2-hour demo cost stays under **\$1.00 USD**.

## ADR-004: Disk Space Management on Local Laptop
- **Status:** Accepted
- **Context:** Environment inspection showed `C:` has only **17.91 GB free** (`181.86 GB` used), while `D:` has **219.18 GB free** (`56.2 GB` used) and Ubuntu WSL2 root disk reports **955 GB** virtual capacity (backed by `ext4.vhdx` on Windows, typically on `C:` by default).
- **Decision:** Keep container images slim (`python:3.12-slim`), prune unused Docker images regularly (`docker system prune`), and configure Docker Desktop WSL data / virtual disk location on `D:` if possible during setup so `C:` does not fill up.

## ADR-005: Terraform S3 Native State Locking (No DynamoDB Table Needed)
- **Status:** Accepted
- **Context:** Older Terraform tutorials required a DynamoDB table alongside S3 for state locking. Terraform `1.10+` (and our pinned `1.17.2`) supports native S3 conditional lockfiles (`use_lockfile = true`).
- **Decision:** Use S3 bucket versioning + SSE encryption + `use_lockfile = true` in the S3 backend, eliminating extra DynamoDB resources while preserving safe concurrent locking.

## ADR-006: Keyless CI/CD via GitHub OIDC
- **Status:** Accepted
- **Context:** Long-lived IAM user access keys stored in GitHub Secrets are a major security risk if leaked.
- **Decision:** Configure an AWS IAM OIDC Identity Provider for `token.actions.githubusercontent.com` and an IAM Role scoped strictly to our `cloudops-app` repository and `main` branch.
