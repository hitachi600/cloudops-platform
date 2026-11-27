# Phase 3 Learning Notes – CI Pipeline

## 1. What We Built
In Phase 3, we created an automated GitHub Actions CI pipeline (`cloudops-app/.github/workflows/ci.yml`) and security/quality configurations:
1. **Unit Tests & Dependency Check (`test` job):** Runs `pip check` and `pytest -v` on every Pull Request and push to `main`. Any failing test stops downstream jobs (`docker-build-and-scan` has `needs: [test, security-scan]`).
2. **Secret & Filesystem Security (`security-scan` job):**
   - **Gitleaks** (`gitleaks/gitleaks-action`) scans commit history for leaked keys/tokens.
   - **Trivy FS** (`aquasecurity/trivy-action`) scans `requirements.txt`, `Dockerfile`, and repository files for `HIGH`/`CRITICAL` vulnerabilities, misconfigurations, and secrets (`exit-code: "1"`).
3. **SonarQube Integration (`sonarqube` job):** Configured via `sonar-project.properties` and `SonarSource/sonarqube-scan-action`, gated cleanly behind `vars.SONAR_ENABLED == 'true'` so it activates automatically once `SONAR_TOKEN` and `SONAR_HOST_URL` are added.
4. **Docker Build & Image Scan (`docker-build-and-scan` job):** Builds the container image and scans it with Trivy before allowing image publishing (which we wire to AWS ECR in Phase 5).
5. **Supply-Chain Hardening:**
   - Top-level `permissions: contents: read` (minimal permissions).
   - Every third-party GitHub Action pinned to a **verified full 40-character commit SHA** rather than a mutable tag like `@v4`.

## 2. Why We Built It
- **Shift-Left Security:** Catching leaked secrets, vulnerable dependencies, or broken tests inside a Pull Request takes seconds and prevents bad code from reaching `main` or Kubernetes.
- **Why Pin Full Commit SHAs:** Mutable Git tags (like `@v4`) can theoretically be moved if an upstream third-party Action repository is compromised. Pinning a 40-character commit SHA guarantees immutable, reproducible execution.
- **Minimal Permissions:** Restricting `GITHUB_TOKEN` to `contents: read` prevents a workflow step from modifying repository code, tags, or releases unless explicitly granted.

## 3. How It Works
1. Developer opens a Pull Request against `main` (or merges to `main`).
2. `test` and `security-scan` run in parallel (fast feedback).
3. Only if **both** pass (`needs: [test, security-scan]`), `docker-build-and-scan` builds the container image and runs Trivy image scanning (`exit-code: "1"`).
4. If `SONAR_ENABLED == 'true'` is configured, `sonarqube` evaluates code smells, coverage, and maintainability gates.

## 4. Important Commands
```bash
# Run the exact local checks performed by CI before pushing
cd cloudops-app
python -m pip check
pytest -v
gitleaks git --no-banner
trivy fs --scanners vuln,misconfig,secret --severity HIGH,CRITICAL --exit-code 1 .
```

## 5. Common Errors & How We Fixed Them
1. **Error:** `gitleaks dir` scanned `.venv/` site-packages and reported a false positive inside `setuptools`.
   - **Fix:** Use `gitleaks git` (which scans Git-tracked commits) and add `skip-dirs: [.venv, .git, .terraform]` in `trivy.yaml`.
2. **Error:** Using unpinned Action tags (`uses: actions/checkout@v4`) triggers security audit warnings.
   - **Fix:** Resolved each Action's release tag to its exact 40-character commit SHA via the GitHub API and annotated the version in comments (`# v7.0.1`).
3. **Error:** SonarQube job fails if a beginner hasn't set up a SonarCloud/SonarQube server yet.
   - **Fix:** Gated the job with `if: ${{ vars.SONAR_ENABLED == 'true' }}` while keeping `sonar-project.properties` ready to enable with one variable + secret.

## 6. Five Interview Questions and Answers

**Q1: Why do we pin GitHub Actions to full 40-character commit SHAs instead of tags like `@v4`?**
- **A:** Git tags are mutable—an attacker who compromises a third-party Action repo can move `@v4` to malicious code. A commit SHA is cryptographically immutable, preventing supply-chain tampering.

**Q2: What does `permissions: contents: read` do in a GitHub Actions workflow?**
- **A:** It enforces the principle of least privilege on the automatic `GITHUB_TOKEN`, ensuring the CI job can clone code but cannot push commits, delete releases, or modify repo settings unless a specific job requests extra scope (like `id-token: write` for OIDC).

**Q3: How do Gitleaks and Trivy complement each other in CI?**
- **A:** Gitleaks specializes in scanning Git commits and diffs for hardcoded secrets/API keys, while Trivy scans dependencies (`requirements.txt`), OS packages inside Docker images, IaC/Dockerfile misconfigurations, and filesystem secrets.

**Q4: Why should `docker-build-and-scan` depend on `needs: [test, security-scan]`?**
- **A:** There is no reason to spend runner minutes building a Docker image if unit tests fail or secrets were leaked—failing fast saves time and compute.

**Q5: How do you ensure a failing unit test or vulnerability blocks deployment?**
- **A:** Run `pytest` without ignoring failures and configure Trivy with `exit-code: "1"` on `HIGH,CRITICAL`. Any non-zero exit code fails the job and prevents downstream publish/deploy jobs (and branch protection rules block merging PRs).

## 7. What I Should Remember
- Never use `permissions: write-all`.
- Always pin third-party GitHub Actions to verified full commit SHAs.
- Always test locally (`pytest`, `gitleaks`, `trivy`) before pushing a PR.
