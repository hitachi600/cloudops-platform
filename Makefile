.PHONY: help setup verify scan-app scan-tf helm-lint kind-up kind-down

help:
	@echo "CloudOps Platform Commands:"
	@echo "  make setup      - Install pinned DevOps CLI tools into ~/.local/bin (WSL2)"
	@echo "  make verify     - Run Gitleaks, Trivy, Terraform validate, and Helm lint"
	@echo "  make helm-lint  - Lint CloudOps Helm chart with dev values"
	@echo "  make kind-up    - Create local Kind Kubernetes cluster"
	@echo "  make kind-down  - Delete local Kind Kubernetes cluster"

setup:
	bash scripts/setup.sh

verify:
	bash scripts/verify.sh

helm-lint:
	cd cloudops-gitops && helm lint helm/cloudops-app -f environments/dev/values.yaml

kind-up:
	kind create cluster --config kubernetes/local/kind-config.yaml

kind-down:
	bash scripts/cleanup-local.sh
