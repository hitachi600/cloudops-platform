#!/usr/bin/env bash
# ==============================================================================
# CloudOps Platform - Official WSL2 DevOps Tool Installer
# Installs pinned, SHA-256 verified versions of Terraform, kubectl, Helm,
# Kind, and AWS CLI v2 into ~/.local/bin (no root/sudo required).
# ==============================================================================
set -euo pipefail

TERRAFORM_VERSION="1.17.2"
KUBECTL_VERSION="v1.37.2"
HELM_VERSION="v4.3.2"
KIND_VERSION="v0.33.0"
GH_VERSION="2.106.0"
TRIVY_VERSION="0.76.2"
GITLEAKS_VERSION="8.30.1"

INSTALL_DIR="${HOME}/.local/bin"
AWS_INSTALL_DIR="${HOME}/.local/aws-cli"
TMP_DIR="$(mktemp -d)"

cleanup() {
  rm -rf "${TMP_DIR}"
}
trap cleanup EXIT

mkdir -p "${INSTALL_DIR}"

echo "=== Installing CloudOps DevOps tools into ${INSTALL_DIR} ==="
echo "Temp working directory: ${TMP_DIR}"

# ------------------------------------------------------------------------------
# 1. Terraform (pinned 1.17.2)
# ------------------------------------------------------------------------------
echo "[1/5] Downloading Terraform v${TERRAFORM_VERSION}..."
cd "${TMP_DIR}"
curl -fsSLO "https://releases.hashicorp.com/terraform/${TERRAFORM_VERSION}/terraform_${TERRAFORM_VERSION}_linux_amd64.zip"
curl -fsSLO "https://releases.hashicorp.com/terraform/${TERRAFORM_VERSION}/terraform_${TERRAFORM_VERSION}_SHA256SUMS"
grep "terraform_${TERRAFORM_VERSION}_linux_amd64.zip" "terraform_${TERRAFORM_VERSION}_SHA256SUMS" | sha256sum -c -
unzip -oq "terraform_${TERRAFORM_VERSION}_linux_amd64.zip" -d "${INSTALL_DIR}"
chmod +x "${INSTALL_DIR}/terraform"

# ------------------------------------------------------------------------------
# 2. kubectl (pinned v1.37.2)
# ------------------------------------------------------------------------------
echo "[2/5] Downloading kubectl ${KUBECTL_VERSION}..."
curl -fsSLO "https://dl.k8s.io/release/${KUBECTL_VERSION}/bin/linux/amd64/kubectl"
curl -fsSLO "https://dl.k8s.io/release/${KUBECTL_VERSION}/bin/linux/amd64/kubectl.sha256"
echo "$(cat kubectl.sha256)  kubectl" | sha256sum -c -
install -m 0755 kubectl "${INSTALL_DIR}/kubectl"

# ------------------------------------------------------------------------------
# 3. Helm (pinned v4.3.2)
# ------------------------------------------------------------------------------
echo "[3/5] Downloading Helm ${HELM_VERSION}..."
curl -fsSLO "https://get.helm.sh/helm-${HELM_VERSION}-linux-amd64.tar.gz"
curl -fsSLO "https://get.helm.sh/helm-${HELM_VERSION}-linux-amd64.tar.gz.sha256sum"
sha256sum -c "helm-${HELM_VERSION}-linux-amd64.tar.gz.sha256sum"
tar -zxf "helm-${HELM_VERSION}-linux-amd64.tar.gz"
install -m 0755 linux-amd64/helm "${INSTALL_DIR}/helm"

# ------------------------------------------------------------------------------
# 4. Kind (pinned v0.33.0)
# ------------------------------------------------------------------------------
echo "[4/5] Downloading kind ${KIND_VERSION}..."
curl -fsSL -o kind "https://kind.sigs.k8s.io/dl/${KIND_VERSION}/kind-linux-amd64"
curl -fsSL -o kind.sha256sum "https://kind.sigs.k8s.io/dl/${KIND_VERSION}/kind-linux-amd64.sha256sum"
# Normalize filename inside checksum file in case upstream lists kind-linux-amd64
awk '{print $1 "  kind"}' kind.sha256sum | sha256sum -c -
install -m 0755 kind "${INSTALL_DIR}/kind"

# ------------------------------------------------------------------------------
# 5. AWS CLI v2 (official Linux x86_64 installer)
# ------------------------------------------------------------------------------
echo "[5/8] Downloading AWS CLI v2..."
curl -fsSL "https://awscli.amazonaws.com/awscli-exe-linux-x86_64.zip" -o "awscliv2.zip"
unzip -oq awscliv2.zip
./aws/install -i "${AWS_INSTALL_DIR}" -b "${INSTALL_DIR}" --update

# ------------------------------------------------------------------------------
# 6. GitHub CLI (pinned 2.106.0)
# ------------------------------------------------------------------------------
echo "[6/8] Downloading GitHub CLI v${GH_VERSION}..."
curl -fsSLO "https://github.com/cli/cli/releases/download/v${GH_VERSION}/gh_${GH_VERSION}_linux_amd64.tar.gz"
curl -fsSLO "https://github.com/cli/cli/releases/download/v${GH_VERSION}/gh_${GH_VERSION}_checksums.txt"
grep "gh_${GH_VERSION}_linux_amd64.tar.gz" "gh_${GH_VERSION}_checksums.txt" | sha256sum -c -
tar -zxf "gh_${GH_VERSION}_linux_amd64.tar.gz"
install -m 0755 "gh_${GH_VERSION}_linux_amd64/bin/gh" "${INSTALL_DIR}/gh"

# ------------------------------------------------------------------------------
# 7. Trivy (pinned 0.76.2)
# ------------------------------------------------------------------------------
echo "[7/8] Downloading Trivy v${TRIVY_VERSION}..."
curl -fsSLO "https://github.com/aquasecurity/trivy/releases/download/v${TRIVY_VERSION}/trivy_${TRIVY_VERSION}_Linux-64bit.tar.gz"
curl -fsSLO "https://github.com/aquasecurity/trivy/releases/download/v${TRIVY_VERSION}/trivy_${TRIVY_VERSION}_checksums.txt"
grep "trivy_${TRIVY_VERSION}_Linux-64bit.tar.gz" "trivy_${TRIVY_VERSION}_checksums.txt" | sha256sum -c -
tar -zxf "trivy_${TRIVY_VERSION}_Linux-64bit.tar.gz"
install -m 0755 trivy "${INSTALL_DIR}/trivy"

# ------------------------------------------------------------------------------
# 8. Gitleaks (pinned 8.30.1)
# ------------------------------------------------------------------------------
echo "[8/8] Downloading Gitleaks v${GITLEAKS_VERSION}..."
curl -fsSLO "https://github.com/gitleaks/gitleaks/releases/download/v${GITLEAKS_VERSION}/gitleaks_${GITLEAKS_VERSION}_linux_x64.tar.gz"
curl -fsSLO "https://github.com/gitleaks/gitleaks/releases/download/v${GITLEAKS_VERSION}/gitleaks_${GITLEAKS_VERSION}_checksums.txt"
grep "gitleaks_${GITLEAKS_VERSION}_linux_x64.tar.gz" "gitleaks_${GITLEAKS_VERSION}_checksums.txt" | sha256sum -c -
tar -zxf "gitleaks_${GITLEAKS_VERSION}_linux_x64.tar.gz"
install -m 0755 gitleaks "${INSTALL_DIR}/gitleaks"

# ------------------------------------------------------------------------------
# Ensure ~/.local/bin is in PATH for bash login and interactive shells
# ------------------------------------------------------------------------------
PATH_EXPORT='export PATH="$HOME/.local/bin:$PATH"'
for rc_file in "${HOME}/.bashrc" "${HOME}/.profile"; do
  touch "${rc_file}"
  if ! grep -Fq '.local/bin' "${rc_file}"; then
    printf '\n# Added by CloudOps setup\n%s\n' "${PATH_EXPORT}" >> "${rc_file}"
  fi
done

echo ""
echo "=== Verification ==="
export PATH="${INSTALL_DIR}:${PATH}"
terraform version
kubectl version --client
helm version --short
kind version
aws --version
gh --version
trivy --version
gitleaks version
echo "=== WSL2 CLI tools installed successfully! ==="
