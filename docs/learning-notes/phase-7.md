# Phase 7 Learning Notes – ArgoCD & GitOps

## 1. What We Built
In Phase 7, we installed **ArgoCD (`v3.6.3`)** inside Kind and connected it declaratively to `cloudops-gitops`:
1. **`cloudops-gitops/argocd/project.yaml`:** `AppProject` (`cloudops`) limiting deployments to namespace `cloudops-dev` and whitelisting only `Namespace`, `Service`, `ServiceAccount`, and `Deployment`.
2. **`cloudops-gitops/argocd/application-dev.yaml` & `kubernetes/local/argocd-app-local.yaml`:** Configures Helm-based GitOps deployment (`helm/cloudops-app` + `environments/dev/values.yaml`) with `automated: { prune: true, selfHeal: true }`.
3. **Live Verifications Performed:**
   - Reconciled `cloudops-dev` to **`Synced / Healthy`** (`2/2` replicas).
   - **Drift Test:** Manually scaled deployment to `1` replica -> ArgoCD `selfHeal: true` automatically restored `2/2` replicas.
   - **Git Rollout Test:** Committed `tag: "0.2.0"` in `cloudops-gitops` -> ArgoCD automatically rolled out `cloudops-api:0.2.0` (`"version": "0.2.0"`).
   - **Git Revert Rollback Test:** Ran `git revert` -> ArgoCD restored `cloudops-api:0.1.0` (`"version": "0.1.0"`).

## 2. Why We Built It
- **Pull-Based Security:** GitHub Actions never holds Kubernetes admin credentials. ArgoCD runs inside the cluster and pulls desired state from Git.
- **Drift Prevention:** Manual `kubectl edit` or `kubectl scale` changes ("snowflake clusters") are detected and automatically corrected (`selfHeal: true`).
- **Auditable Rollback:** `git log` in `cloudops-gitops` records every release, and `git revert` cleanly rolls back production without imperative `kubectl` hacks.

## 3. How It Works
1. `argocd-repo-server` clones `cloudops-gitops` and renders the Helm chart with `environments/dev/values.yaml`.
2. `argocd-application-controller` compares the rendered manifests against live Kubernetes resources in `cloudops-dev`.
3. Whenever live state differs (new Git commit or manual `kubectl` change), ArgoCD syncs Kubernetes back to the Git commit and reports `Synced / Healthy`.

## 4. Important Commands
```bash
# Check ArgoCD pods and Application sync/health state
kubectl get pods -n argocd
kubectl get application cloudops-dev -n argocd

# Trigger an immediate hard refresh from Git
kubectl annotate application cloudops-dev -n argocd argocd.argoproj.io/refresh=hard --overwrite

# Roll back declaratively via GitOps
cd cloudops-gitops
git revert --no-edit HEAD
git push
```

## 5. Common Errors & How We Fixed Them
1. **Error:** `alpine/git` container exited immediately because `alpine/git` defaults to `ENTRYPOINT ["git"]` and lacks `git-daemon` out of the box.
   - **Fix:** Passed `--entrypoint sh` and `apk add --no-cache git-daemon` to run a lightweight local Git server inside the Kind Docker network.
2. **Error:** Helm release `cloudops-app` created `cloudops-app-cloudops-app` Deployment names when `Release.Name` matched `Chart.Name`.
   - **Fix:** Updated `_helpers.tpl` with `{{- if contains $name .Release.Name }}` so the Deployment and Service names stay cleanly `cloudops-app`.

## 6. Five Interview Questions and Answers

**Q1: What is the difference between `Synced` and `Healthy` in ArgoCD?**
- **A:** `Synced` means the YAML definitions applied in the cluster match the Git repository commit. `Healthy` means the running Kubernetes workloads actually succeeded (for example, Deployment Pods passed `readinessProbe` and reached `2/2` Ready).

**Q2: What happens if `selfHeal: true` is enabled and someone runs `kubectl scale --replicas=1` manually?**
- **A:** ArgoCD detects the replica count differs from Git (`OutOfSync`) and immediately patches the Deployment back to `2` replicas.

**Q3: Why do we enable `prune: true` carefully in ArgoCD?**
- **A:** `prune: true` automatically deletes Kubernetes resources when their files are removed from Git. That keeps clusters clean, but requires PR review and `AppProject` guardrails so accidental deletions in Git don't delete critical resources unnoticed.

**Q4: Why should you use `git revert` instead of `helm rollback` in an ArgoCD-managed cluster?**
- **A:** A manual `helm rollback` creates drift against Git—ArgoCD's `selfHeal: true` will revert your rollback right back to the broken Git commit! `git revert` updates Git itself cleanly.

**Q5: How does `argocd/project.yaml` enforce least privilege inside the cluster?**
- **A:** `AppProject` restricts which destination namespaces (`cloudops-dev`) and Kubernetes resource kinds (`Service`, `ServiceAccount`, `Deployment`) the application is allowed to deploy.

## 7. What I Should Remember
- GitOps = Git is the single source of truth; never leave manual `kubectl` edits in production.
- `Synced` != `Healthy` — always verify both!
- Rollbacks in ArgoCD happen via `git revert`, never manual `helm rollback`.
