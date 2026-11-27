# Phase 5 Learning Notes – Amazon ECR & Secure AWS Authentication (OIDC)

## 1. What We Built
In Phase 5, we prepared keyless, least-privilege CI/CD publishing to Amazon ECR:
1. **Terraform ECR Repository (`terraform/modules/ecr/main.tf`):**
   - `image_tag_mutability = "IMMUTABLE"` so existing release tags can never be overwritten.
   - `scan_on_push = true` + AES-256 encryption + lifecycle policy retaining the latest 10 tagged images.
2. **Terraform GitHub OIDC Role (`terraform/modules/iam-oidc/main.tf`):**
   - Configures an AWS IAM OpenID Connect provider for `token.actions.githubusercontent.com`.
   - Restricts `AssumeRoleWithWebIdentity` strictly to `repo:<owner>/cloudops-app:ref:refs/heads/main`.
   - Grants repository-scoped ECR push permissions (`ecr:PutImage`, `ecr:InitiateLayerUpload`, `ecr:UploadLayerPart`, etc.) limited to our single ECR repository ARN.
3. **GitHub Actions OIDC Publish Job (`cloudops-app/.github/workflows/ci.yml`):**
   - Runs **only** on `push` to `main` (and after `docker-build-and-scan` passes) when `vars.AWS_ECR_ENABLED == 'true'`.
   - Uses `permissions: id-token: write, contents: read` with `aws-actions/configure-aws-credentials` and `aws-actions/amazon-ecr-login` (both pinned to full commit SHAs).
   - Tags images with immutable Git commit SHA (`sha-<7-char-sha>`) and updates `cloudops-gitops/environments/eks-dev/values.yaml`.

## 2. Why We Built It
- **Zero Static AWS Keys:** Storing `AWS_ACCESS_KEY_ID` and `AWS_SECRET_ACCESS_KEY` in GitHub Secrets creates long-lived blast radius if leaked. OIDC mints short-lived STS tokens valid only for ~15–60 minutes.
- **Branch & Repo Restriction:** Even if someone forks your repo and opens a Pull Request with a modified workflow, AWS IAM rejects the OIDC token because the `sub` claim does not match `repo:<owner>/cloudops-app:ref:refs/heads/main`.
- **Immutable Tagging Strategy:** Tagging images as `sha-<shortsha>` (plus semantic tags like `0.1.0`) makes every deployment in `cloudops-gitops` traceable to an exact Git commit.

## 3. How It Works
1. GitHub Actions requests a signed OIDC JWT token from GitHub's OIDC endpoint (`id-token: write`).
2. `aws-actions/configure-aws-credentials` calls AWS `sts:AssumeRoleWithWebIdentity` with that JWT.
3. AWS IAM verifies GitHub's signature and checks `aud == sts.amazonaws.com` and `sub == repo:<owner>/cloudops-app:ref:refs/heads/main`.
4. AWS STS returns temporary credentials (`AccessKeyId`, `SecretAccessKey`, `SessionToken`) for that single job.
5. `docker push` uploads the verified image to ECR, and CI commits the new tag into `cloudops-gitops`.

## 4. Important Commands
```bash
# Authenticate local Docker to Amazon ECR (expires in 12 hours)
aws ecr get-login-password --region ap-south-1 \
  | docker login --username AWS --password-stdin <account-id>.dkr.ecr.ap-south-1.amazonaws.com

# List pushed immutable image tags in ECR
aws ecr list-images --repository-name cloudops-api --region ap-south-1
```

## 5. Common Errors & How We Fixed Them
1. **Error:** `Not authorized to perform sts:AssumeRoleWithWebIdentity` in GitHub Actions.
   - **Fix:** Check the IAM trust policy `sub` condition (`repo:<exact-owner>/cloudops-app:ref:refs/heads/main`) and ensure `permissions: id-token: write` is set on the job.
2. **Error:** `ImageTagAlreadyExistsException` when pushing to ECR.
   - **Fix:** Because `IMMUTABLE` tags are enabled intentionally, always push unique tags (`sha-<commit>`) instead of reusing `latest` or `v1`.

## 6. Five Interview Questions and Answers

**Q1: How does GitHub OIDC authentication to AWS work without access keys?**
- **A:** GitHub Actions issues a short-lived signed JWT containing claims (`repository`, `ref`, `aud`). AWS IAM validates the JWT against the registered GitHub OIDC provider and exchanges it via `sts:AssumeRoleWithWebIdentity` for temporary STS credentials.

**Q2: How do you prevent a forked repository's Pull Request from assuming your AWS IAM OIDC role?**
- **A:** Restrict the IAM trust policy `StringEquals` condition on `token.actions.githubusercontent.com:sub` to `repo:<your-org>/<your-repo>:ref:refs/heads/main`, and only trigger the OIDC deploy job on `push` to `main`.

**Q3: Why do we use `IMMUTABLE` image tags in Amazon ECR?**
- **A:** Immutable tags stop builds from overwriting previously released images. That guarantees every Kubernetes Pod running `sha-abc1234` runs the exact digest that passed Trivy scanning.

**Q4: Why does `ecr:GetAuthorizationToken` use `resources = ["*"]` while `PutImage` uses the repository ARN?**
- **A:** `ecr:GetAuthorizationToken` is an account/region-level API action that does not support resource-level ARN scoping in AWS IAM, whereas layer uploads and `PutImage` can and should be restricted to the exact repository ARN.

**Q5: What should CI do after pushing an image to ECR in a GitOps workflow?**
- **A:** Instead of running `kubectl set image` directly, CI commits the new immutable image tag into the separate `cloudops-gitops` repository so ArgoCD reconciles the cluster declaratively.

## 7. What I Should Remember
- Never put long-lived `AWS_ACCESS_KEY_ID` / `AWS_SECRET_ACCESS_KEY` into GitHub Secrets when OIDC is available.
- Always restrict OIDC `sub` claims to your exact repository and protected branch.
- Always use unique immutable tags (`sha-<short>`) and never overwrite `:latest`.
