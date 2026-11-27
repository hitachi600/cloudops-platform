# Phase 4 Learning Notes – Terraform & AWS Infrastructure

## 1. What We Built
In Phase 4, we designed and validated a modular Terraform codebase (`terraform/`) **without creating any AWS resources yet**:
1. **Remote State Bootstrap (`terraform/bootstrap/`):** Provisions a versioned, encrypted, public-access-blocked S3 bucket (`prevent_destroy = true`) to hold remote state and `.tflock` lock files (`use_lockfile = true` in Terraform `1.17.2`).
2. **VPC Module (`terraform/modules/vpc/`):**
   - VPC (`10.0.0.0/16`) across 2 Availability Zones (`ap-south-1a`, `ap-south-1b`).
   - 2 Public Subnets + 2 Private Subnets + Internet Gateway + free **S3 Gateway VPC Endpoint**.
   - **Cost-Controlled NAT Gateway:** Toggled via `enable_nat_gateway` (defaults to `false` so you never pay `~$41/mo` while developing).
   - Restricted `app_workload` Security Group (no open SSH port `22`).
3. **ECR Module (`terraform/modules/ecr/`):** Private Docker registry with `IMMUTABLE` image tags, `scan_on_push = true`, AES-256 encryption, and an automated lifecycle policy keeping the latest 10 tagged images.
4. **GitHub OIDC Module (`terraform/modules/iam-oidc/`):** Keyless AWS IAM Role trusted *only* by `repo:<owner>/cloudops-app:ref:refs/heads/main`, with repository-scoped ECR push permissions.
5. **EKS Module (`terraform/modules/eks/`):** Cost-gated (`enable_eks = false` by default) EKS `1.36` cluster in private subnets, CloudWatch log groups with 7-day retention, managed worker nodes (`2× t3.medium`), and IRSA OIDC provider.

## 2. Why We Built It
- **Infrastructure as Code (IaC):** Manually clicking in the AWS Console is error-prone and hard to clean up. Terraform creates, tracks, and destroys everything reproducibly.
- **S3 Native State Locking (`use_lockfile = true`):** Terraform `1.17.x` writes a `.tflock` file directly in S3, preventing two engineers or CI jobs from corrupting state without needing an extra DynamoDB table.
- **Cost Safety Flags (`enable_eks`, `enable_nat_gateway`):** Separating foundational low-cost resources (VPC, ECR, OIDC) from hourly compute (`EKS` + `NAT Gateway`) ensures zero surprise AWS bills.

## 3. How It Works
1. First, `terraform/bootstrap/` creates the S3 state bucket using local state once.
2. Next, `terraform/backend.tf` points to that S3 bucket with `use_lockfile = true` and `encrypt = true`.
3. Every `terraform plan` and `terraform apply` creates a `<key>.tflock` lock object in S3 while running and deletes it when done.
4. Before any `apply`, we review every resource in `terraform plan`, check public exposure, and confirm costs.

## 4. Important Commands
```bash
# Format and validate all Terraform code offline (creates 0 AWS resources)
cd terraform
terraform fmt -check -recursive
terraform init -backend=false
terraform validate

# Scan Terraform IaC for security misconfigurations using Trivy
trivy config --severity HIGH,CRITICAL .

# Later, after AWS authentication and approval:
terraform plan -var-file=environments/dev/dev.tfvars -out=tfplan
terraform apply tfplan
```

## 5. Common Errors & How We Fixed Them
1. **Error:** Using `dynamodb_table` in `backend "s3"` triggers deprecation warnings in modern Terraform (`1.10+`/`1.17.x`).
   - **Fix:** Use `use_lockfile = true` inside `backend "s3"` for native S3 state locking.
2. **Error:** Leaving `map_public_ip_on_launch = true` or `0.0.0.0/0` SSH ingress triggers Trivy IaC security failures.
   - **Fix:** Set `map_public_ip_on_launch = false` on subnets, place worker nodes in private subnets, and allow only VPC-internal port `8080` ingress.
3. **Error:** `terraform validate` fails on a fresh checkout before `terraform init`.
   - **Fix:** Run `terraform init -backend=false` to download providers locally and validate modules without needing AWS credentials or S3 yet.

## 6. Five Interview Questions and Answers

**Q1: How does Terraform S3 native state locking (`use_lockfile = true`) work without DynamoDB?**
- **A:** Starting in Terraform 1.10+, the S3 backend uses S3 conditional writes (`If-None-Match`) to atomically create a `<state-key>.tflock` object during `plan`/`apply` and remove it when finished, eliminating the extra DynamoDB table.

**Q2: Why do we need a separate `terraform/bootstrap/` folder for the S3 state bucket?**
- **A:** It solves the chicken-and-egg problem: Terraform cannot store state inside an S3 bucket that doesn't exist yet. We create the S3 bucket once with `bootstrap/`, enable versioning and `prevent_destroy`, then migrate the main stack's state into it.

**Q3: Why should EKS worker nodes run in private subnets instead of public subnets?**
- **A:** Private subnets have no direct route from the Internet Gateway, so worker nodes do not get public IPs and cannot be directly probed or attacked from the internet.

**Q4: Why do we set `image_tag_mutability = "IMMUTABLE"` on Amazon ECR?**
- **A:** Immutable tags prevent someone (or CI) from silently overwriting an existing version tag like `sha-a1b2c3d` or `0.1.0`. Every build gets a unique tag, guaranteeing repeatable deployments and reliable rollbacks.

**Q5: Why should you always save `terraform plan -out=tfplan` before running `terraform apply`?**
- **A:** Saving the plan guarantees that `terraform apply` executes the *exact* changes you reviewed and approved, preventing unexpected resource deletions if someone changed variables or infrastructure in between.

## 7. What I Should Remember
- Never commit `.tfstate`, `.tfstate.backup`, `tfplan`, or `.terraform/` to Git.
- Never run `terraform apply` or `terraform destroy` without first inspecting the plan and confirming costs.
- Keep `enable_eks = false` and `enable_nat_gateway = false` until you are actively running the cloud demo.
