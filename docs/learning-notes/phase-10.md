# Phase 10 Learning Notes – Failure Simulation & Rollback

## 1. What We Built & Executed Live
In Phase 10, we simulated a real broken deployment in Kind managed by ArgoCD, diagnosed it using Kubernetes events and pod logs, rolled back via `git revert`, and measured actual recovery time:
1. **Faulty Release (`cloudops-api:0.2.2-broken`):** Built an image returning HTTP `503` on `/health` and `/ready` with JSON error logs (`{"level": "ERROR", "msg": "simulated health failure"}`), loaded it into Kind, and committed `tag: "0.2.2-broken"` (`c6cf5cb`) to `cloudops-gitops`.
2. **Observed Failure:**
   - ArgoCD reported `Synced / Progressing` (new pod stuck `0/1 Running`, `Ready: False`).
   - `kubectl describe pod` showed `Warning Unhealthy: Liveness probe failed: HTTP probe failed with statuscode: 503` and `Readiness probe failed: HTTP probe failed with statuscode: 503`.
   - Crucially, the two existing `0.1.0` pods stayed `1/1 Running` during the failed rolling update so the service did not suffer total downtime.
3. **Rollback & Measured Recovery Time (MTTR):**
   - Ran `git revert --no-edit HEAD` (`9e301cb`), pushed to `cloudops-gitops`, and refreshed ArgoCD.
   - **Measured MTTR (to `Synced/Healthy` with old broken pod terminated and `2/2` `0.1.0` pods running):** **`34.84 seconds`**.

## 2. Why We Built It
- Untested rollback procedures fail during real incidents. Practicing failure reproduction, log/event inspection, and GitOps revert proves the platform actually protects users and recovers rapidly.

## 3. How It Works
1. Kubernetes rolling update creates 1 new pod (`maxSurge`) before terminating healthy pods.
2. `readinessProbe` (`/ready`) returns `503`, so Kubernetes refuses to send Service traffic to the broken pod or terminate the remaining healthy `0.1.0` pods.
3. Running `git revert` restores `tag: "0.1.0"` as a new commit (`9e301cb`), preserving full audit history, and ArgoCD terminates the broken ReplicaSet and restores `2/2` healthy pods.

## 4. Important Commands
```bash
# Inspect Deployment rollout and ArgoCD status
kubectl get application cloudops-dev -n argocd
kubectl get pods -n cloudops-dev

# Inspect Kubernetes Events and Pod failure reasons
kubectl get events -n cloudops-dev --sort-by='.lastTimestamp'
kubectl describe pod <broken-pod> -n cloudops-dev
kubectl logs <broken-pod> -n cloudops-dev --tail=20

# Declarative GitOps rollback
cd cloudops-gitops
git revert --no-edit HEAD
git push
```

## 5. Common Errors & Real Lesson Learned
1. **Lesson (`0.2.1-broken` test):** Our first test image baked `ENV APP_HEALTHY="false"` into the Dockerfile, yet the pod still became `1/1 Ready`!
   - **Why:** Kubernetes Pod `env:` variables in `deployment.yaml` (coming from `environments/dev/values.yaml` `APP_HEALTHY: "true"`) **override** `ENV` instructions inside the Docker image!
   - **Fix:** Built `0.2.2-broken` with an HTTP handler returning `503` regardless of env vars, which accurately reproduced `Liveness probe failed` and `Readiness probe failed` (`503`) events.

## 6. Five Interview Questions and Answers

**Q1: What is MTTR, and what was your measured MTTR in CloudOps?**
- **A:** MTTR (Mean Time to Recovery) is how fast a system returns to healthy operation after an incident begins or rollback is triggered. In our Kind GitOps simulation, reverting the faulty `0.2.2-broken` commit restored `Synced/Healthy` with `2/2` `0.1.0` pods in **34.84 seconds**.

**Q2: Why didn't our broken `0.2.2-broken` deployment take down the entire API?**
- **A:** Kubernetes's default `RollingUpdate` strategy + `readinessProbe` (`/ready`) kept the healthy `0.1.0` pods serving traffic while holding the failing `0.2.2-broken` pod at `0/1 Ready`.

**Q3: Why do Dockerfile `ENV` defaults get ignored when Kubernetes `Deployment.spec.containers[].env` defines the same key?**
- **A:** Container runtime env vars injected by Kubernetes take precedence over `ENV` baked into the image—helpful for per-environment config, and important to remember during debugging.

**Q4: How do you distinguish an application bug (`503`) from an infrastructure/registry error (`ImagePullBackOff`)?**
- **A:** Check `kubectl get pods` and `kubectl describe pod`: `ImagePullBackOff` fails before container start (registry/tag/IAM), whereas `503` shows `Running` (`0/1 Ready`) with `Unhealthy` probe events and HTTP `503` lines in `kubectl logs`.

**Q5: Why is `git revert` preferred over `git reset --hard` + `git push --force` during an incident?**
- **A:** `git revert` creates a safe forward commit preserving the incident audit trail and never rewrites shared branch history.

## 7. What I Should Remember
- Pod `env:` overrides Dockerfile `ENV`.
- `readinessProbe` is your frontline protection against partial/bad rollouts hitting users.
- Always record root cause, timeline, and honest MTTR after an incident simulation.
