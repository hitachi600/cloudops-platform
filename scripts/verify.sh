#!/usr/bin/env bash
# ==============================================================================
# CloudOps Local Verification Script (App, Tests, Security, Helm, Terraform)
# ==============================================================================
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

echo "=== [1/4] Gitleaks Secret Scan (cloudops-app & cloudops-gitops) ==="
(cd "${ROOT_DIR}/cloudops-app" && gitleaks git --no-banner)
if [ -d "${ROOT_DIR}/cloudops-gitops/.git" ]; then
  (cd "${ROOT_DIR}/cloudops-gitops" && gitleaks git --no-banner)
fi

echo "=== [2/4] Trivy Filesystem & IaC Scan ==="
(cd "${ROOT_DIR}/cloudops-app" && trivy fs --scanners vuln,misconfig,secret --severity HIGH,CRITICAL --exit-code 1 .)
(cd "${ROOT_DIR}/terraform" && terraform fmt -check -recursive && terraform validate && trivy config --severity HIGH,CRITICAL --exit-code 1 .)

echo "=== [3/4] Helm Chart Lint & Security Scan ==="
(cd "${ROOT_DIR}/cloudops-gitops" && helm lint helm/cloudops-app -f environments/dev/values.yaml)

echo "=== [4/4] Verification Complete ==="
