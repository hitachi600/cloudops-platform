#!/usr/bin/env bash
# ==============================================================================
# CloudOps AWS Preflight Check (Read-Only - Never prints secrets/credentials)
# ==============================================================================
set -euo pipefail

echo "=== CloudOps AWS Preflight Check ==="

for cmd in aws terraform kubectl helm; do
  if ! command -v "${cmd}" >/dev/null 2>&1; then
    echo "ERROR: Required tool '${cmd}' is not installed in PATH."
    exit 1
  fi
done

REGION="$(aws configure get region || true)"
echo "Configured AWS Region: ${REGION:-not-set}"

if aws sts get-caller-identity --output json >/dev/null 2>&1; then
  echo "AWS CLI Authentication: VALID (non-root check recommended below)"
  ARN="$(aws sts get-caller-identity --query 'Arn' --output text)"
  if echo "${ARN}" | grep -q ":root$"; then
    echo "WARNING: You appear to be using root credentials! Switch to an IAM user/role."
    exit 1
  fi
  echo "Identity type verified (not root)."
else
  echo "ERROR: AWS credentials not active. Run 'aws configure' or 'aws sso login' first."
  exit 1
fi
