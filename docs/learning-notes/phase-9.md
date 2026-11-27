# Phase 9 Learning Notes – Monitoring & Logging

## 1. What We Built
In Phase 9, we deployed observability and alerting for CloudOps:
1. **Prometheus + Alertmanager + Grafana (`monitoring/prometheus/values-kind.yaml`):**
   - Deployed `kube-prometheus-stack` into the `monitoring` namespace on Kind.
   - Configured `additionalScrapeConfigs` (`kubernetes_sd_configs`, `role: pod` in `cloudops-dev`) to discover pods annotated with `prometheus.io/scrape: "true"`.
2. **Prometheus Alert Rules (`monitoring/alerts/cloudops-alerts.yaml`):**
   - `CloudOpsHighErrorRate` (`> 5%` HTTP 5xx over 2m)
   - `CloudOpsHighLatencyP95` (`p95 > 0.5s` over 2m)
   - `CloudOpsPodDown` (`available replicas < 1`)
   - `CloudOpsHighContainerRestarts` (`> 2` restarts in 10m)
3. **Grafana Dashboard (`monitoring/grafana/cloudops-dashboard.json`):**
   - 7 panels monitoring HTTP request rate, 4xx/5xx errors, p95 response time, available pods, container restarts, pod CPU, and pod memory working set (`http://127.0.0.1:30300`).
4. **CloudWatch Logging Readiness (`terraform/modules/eks/main.tf` + `src/app.py`):**
   - Flask logs structured JSON to `stdout`, and Terraform defines `/aws/eks/<cluster>/cluster` + `/aws/cloudops/<cluster>/application` with `7`-day retention and `CloudWatchAgentServerPolicy` on EKS nodes (ready for Phase 8 EKS).

## 2. Why We Built It
- Health checks alone (`/health`) only tell you if a process is alive—Prometheus and Grafana show traffic trends, latency spikes, error percentages, and resource pressure *before* customers experience outages.
- Setting `7`-day retention on CloudWatch and `2d` retention on Kind Prometheus prevents unbounded log/metric storage bills.

## 3. How It Works
1. Flask increments `http_requests_total` and observes latency in `http_request_duration_seconds` on every request, serving them at `/metrics`.
2. Prometheus discovers `cloudops-app` pods via Kubernetes Service Discovery and scrapes `:8080/metrics` every 15s.
3. Prometheus evaluates `cloudops-api.rules` continuously and sends firing alerts to Alertmanager.
4. Grafana queries Prometheus using PromQL to visualize app and Kubernetes metrics in real time.

## 4. Important Commands
```bash
# Deploy or upgrade monitoring stack
helm upgrade --install monitoring prometheus-community/kube-prometheus-stack \
  --namespace monitoring --create-namespace -f monitoring/prometheus/values-kind.yaml --wait

# Apply alert rules
kubectl apply -f monitoring/alerts/cloudops-alerts.yaml

# Check pods and retrieve Grafana admin password (never commit passwords!)
kubectl get pods -n monitoring
kubectl get secret monitoring-grafana -n monitoring -o jsonpath="{.data.admin-password}"

# Port-forward Prometheus UI
kubectl port-forward -n monitoring svc/monitoring-kube-prometheus-prometheus 9090:9090
```

## 5. Common Errors & How We Fixed Them
1. **Error:** `monitoring-grafana` entered `CrashLoopBackOff` during initial install with `Last State: Terminated, Reason: OOMKilled, Exit Code: 137`.
   - **Fix:** Checked `kubectl describe pod` and `kubectl logs --previous`, saw Grafana `13.3.2` exceeded the initial `256Mi` memory limit during startup migrations, raised `limits.memory` to `512Mi` in `values-kind.yaml`, and re-ran `helm upgrade`.
2. **Error:** `http_requests_total` showed empty until traffic hit `/`.
   - **Fix:** Remembered `src/app.py` excludes `/metrics` scrapes from incrementing `http_requests_total`; generating traffic to `/` and `/health` populated the metric immediately.

## 6. Five Interview Questions and Answers

**Q1: How does Prometheus collect metrics from `cloudops-app` pods without hardcoding pod IPs?**
- **A:** Pod IPs change on every restart, so Prometheus uses `kubernetes_sd_configs` (`role: pod`) to query the Kubernetes API dynamically and relabel pods carrying `prometheus.io/scrape: "true"` to scrape `:8080/metrics`.

**Q2: What happens if a container exceeds its Kubernetes memory limit (`limits.memory`)?**
- **A:** The Linux kernel OOM killer terminates the process with `Exit Code 137` (`OOMKilled`), and kubelet restarts the pod (`CrashLoopBackOff` if it repeats—exactly what happened with Grafana at `256Mi`).

**Q3: Why do we use `rate()` around `http_requests_total` in PromQL?**
- **A:** `http_requests_total` is a monotonically increasing `Counter`. `rate(...[1m])` calculates the per-second rate of increase over 1 minute and automatically handles counter resets when pods restart.

**Q4: Why does `CloudOpsHighErrorRate` use `clamp_min(..., 0.001)` in the denominator?**
- **A:** When traffic is zero (`0 req/s`), dividing `5xx / total` would produce `NaN`; `clamp_min` prevents divide-by-zero false or broken alert evaluations.

**Q5: How do container `stdout` JSON logs reach AWS CloudWatch in EKS?**
- **A:** An in-cluster DaemonSet log shipper (like Fluent Bit or the Amazon CloudWatch Observability add-on) tails container `stdout` files on each node and uses the node/IRSA `CloudWatchAgentServerPolicy` to push JSON log events to CloudWatch Log Groups.

## 7. What I Should Remember
- Always inspect `kubectl describe pod` for `OOMKilled (Exit Code 137)` when a heavy container like Grafana crashes on startup.
- Keep retention windows explicit (`2d` local Prometheus, `7d` CloudWatch) to control storage cost.
- Prometheus `/targets` and `/rules` APIs verify both scraping and alerting faster than guessing in Grafana.
