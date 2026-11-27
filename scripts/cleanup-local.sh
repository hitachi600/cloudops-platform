#!/usr/bin/env bash
# ==============================================================================
# CloudOps Local Cleanup Script (Removes Kind cluster & temp Docker containers)
# ==============================================================================
set -euo pipefail

CLUSTER_NAME="cloudops-local"

if kind get clusters 2>/dev/null | grep -qx "${CLUSTER_NAME}"; then
  echo "Deleting Kind cluster '${CLUSTER_NAME}'..."
  kind delete cluster --name "${CLUSTER_NAME}"
else
  echo "Kind cluster '${CLUSTER_NAME}' is not running."
fi

echo "Local Kubernetes cleanup complete. (AWS resources are untouched.)"
