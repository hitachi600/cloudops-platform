# Phase 6 Learning Notes – Kubernetes & Helm

## 1. What We Built
In Phase 6, we stood up a local 2-node Kubernetes cluster using **Kind** and deployed the CloudOps Flask API via **Helm**:
1. **Local Kind Cluster (`kubernetes/local/kind-config.yaml`):** 1 control-plane + 1 worker node (`v1.37.0`), mapping host port `8080` to Service NodePort `30080` and `30300` for Grafana.
2. **Hardened Helm Chart (`cloudops-gitops/helm/cloudops-app/`):**
   - Namespace `cloudops-dev`, 2 replicas, non-root `securityContext` (`UID 10001`), `readOnlyRootFilesystem: true`, `capabilities.drop: ["ALL"]`, `automountServiceAccountToken: false`.
   - `emptyDir` volume mounts at `/tmp` and `/home/appuser/.gunicorn` so Gunicorn runs cleanly with a read-only root filesystem.
   - `livenessProbe` (`/health`), `readinessProbe` (`/ready`), and CPU/memory `requests` & `limits`.
   - Tested pod deletion auto-recovery, `helm upgrade` to `0.2.0`, and `helm rollback` back to `0.1.0`.

## 2. Why We Built It
- **Kubernetes** automates scheduling, self-healing (recreating deleted/crashed pods), zero-downtime rolling updates, and internal Service load balancing.
- **Helm** avoids duplicating YAML files across environments: one chart renders `dev` (Kind `NodePort`) and `eks-dev` (EKS `ClusterIP` + ECR image) safely.
- **Kind** lets us test real Kubernetes security contexts, probes, and Helm rollbacks locally for **\$0.00** before paying for AWS EKS.

## 3. How It Works
1. `kind load docker-image` copies local Docker images into the Kind nodes (`containerd`).
2. `helm upgrade --install` renders templates using `environments/dev/values.yaml` and submits `ServiceAccount`, `Service`, and `Deployment` to Kubernetes.
3. The Deployment's ReplicaSet maintains `2` pods; `kubelet` verifies `/ready` before adding pod IPs to `Service` Endpoints, and `/health` before restarting stuck containers.
4. `helm upgrade` stores a new release secret (revision 2), and `helm rollback` cleanly restores revision 1 as revision 3.

## 4. Important Commands
```bash
# Create / check Kind cluster
kind create cluster --config kubernetes/local/kind-config.yaml
kubectl get nodes -o wide

# Load local Docker image into Kind
kind load docker-image cloudops-api:0.1.0 --name cloudops-local

# Lint, deploy, upgrade, and rollback with Helm
helm lint cloudops-gitops/helm/cloudops-app -f cloudops-gitops/environments/dev/values.yaml
helm upgrade --install cloudops-app cloudops-gitops/helm/cloudops-app -n cloudops-dev --create-namespace -f cloudops-gitops/environments/dev/values.yaml --wait
helm history cloudops-app -n cloudops-dev
helm rollback cloudops-app 1 -n cloudops-dev --wait

# Inspect pods, events, logs, and endpoints
kubectl get pods,svc,endpoints -n cloudops-dev
kubectl describe pod <pod-name> -n cloudops-dev
kubectl logs -n cloudops-dev -l app.kubernetes.io/name=cloudops-app --tail=20
```

## 5. Common Errors & How We Fixed Them
1. **Error:** `ImagePullBackOff` on Kind because `cloudops-api:0.1.0` only existed in Docker Desktop, not inside Kind node `containerd`.
   - **Fix:** Run `kind load docker-image cloudops-api:0.1.0 --name cloudops-local` and set `pullPolicy: IfNotPresent` in `environments/dev/values.yaml`.
2. **Error:** Gunicorn fails under `readOnlyRootFilesystem: true` (`Read-only file system: '/home/appuser/.gunicorn'`).
   - **Fix:** Mount `emptyDir` volumes at `/tmp` and `/home/appuser/.gunicorn` in `deployment.yaml`.
3. **Error:** `docker` inside WSL2 wasn't enabled in Docker Desktop GUI yet.
   - **Fix:** Installed SHA-256 verified Windows `kind.exe`, `kubectl.exe`, and `helm.exe` into `D:\cloudops-bin` so Kind talks directly to Docker Desktop on Windows.

## 6. Five Interview Questions and Answers

**Q1: What happens internally when you delete a Pod managed by a Kubernetes Deployment?**
- **A:** The Pod is owned by a ReplicaSet (`desired=2`). As soon as the Pod terminates, the ReplicaSet controller notices `current=1 < desired=2` and immediately schedules a new replacement Pod.

**Q2: What is the difference between `resources.requests` and `resources.limits`?**
- **A:** `requests` is the guaranteed minimum CPU/RAM the Kubernetes scheduler reserves on a node for placement. `limits` is the hard ceiling—exceeding CPU throttles the container, while exceeding memory causes an `OOMKilled` (`Exit Code 137`) restart.

**Q3: Why do we set `readOnlyRootFilesystem: true` and `capabilities.drop: ["ALL"]` in Kubernetes?**
- **A:** Even if an attacker compromises the application, they cannot write malware/scripts to `/app` or `/usr/bin` and have zero Linux kernel capabilities, dramatically limiting blast radius.

**Q4: How does Helm track releases and perform `helm rollback`?**
- **A:** Helm stores each rendered release revision as a compressed Secret in the target namespace. `helm rollback <release> <rev>` renders that previous revision's manifests and applies them as a new revision.

**Q5: Why did we verify `/ready`, `/health`, and pod deletion in Kind before touching EKS?**
- **A:** Testing locally in Kind catches YAML, probe, port, and permission bugs in seconds for `$0.00`, saving AWS compute cost and debugging time on EKS.

## 7. What I Should Remember
- Always check `kubectl get events` and `kubectl describe pod` when a Pod isn't `1/1 Ready`.
- Never test directly on EKS first when Kind can validate 90% of your Kubernetes manifests locally for free.
- Keep `APP_VERSION` mapped cleanly from `image.tag` so `/` and `/health` always tell you which version is running.
