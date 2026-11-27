# Phase 1 Learning Notes – Application & Git Workflow

## 1. What We Built
In Phase 1, we created the application repository (`cloudops-app/`) as an independent Git repository inside our workspace:
1. **Python Flask API** (`cloudops-app/src/app.py`):
   - `GET /` — Returns JSON service metadata (`service`, `version`, `environment`, `status`, `timestamp`, `endpoints`).
   - `GET /health` — Liveness endpoint (`200` when healthy, `503` when `APP_HEALTHY=false`).
   - `GET /ready` — Readiness endpoint (`200` when ready, `503` otherwise).
   - `GET /metrics` — Exposes Prometheus metrics (`http_requests_total`, `http_request_duration_seconds`, `cloudops_app_up`).
   - Structured JSON access logging to `stdout` (ready for Docker and AWS CloudWatch Logs).
2. **Unit Tests** (`cloudops-app/tests/test_app.py`): 6 automated `pytest` tests verifying every endpoint, unhealthy `503` behavior, Prometheus metric counters, and `404` JSON error handling.
3. **Pinned Dependencies**: `requirements.txt` (runtime only: `Flask==3.1.3`, `gunicorn==27.0.1`, `prometheus-client==0.26.0`) and `requirements-dev.txt` (adds `pytest==9.2.0`).
4. **Git Branching & PR Workflow**: Initialized `cloudops-app` with `main`, `.gitignore`, `.github/PULL_REQUEST_TEMPLATE.md`, and a `feature/flask-api` branch merged cleanly via `--no-ff`.

## 2. Why We Built It
- **Separate Runtime vs. Dev Dependencies:** Keeping `pytest` out of `requirements.txt` keeps the production Docker container smaller and reduces its attack surface.
- **`/health` and `/ready` Endpoints:** Kubernetes and load balancers need automated HTTP checks to know whether a container is alive (`/health`) and ready to accept user traffic (`/ready`).
- **`/metrics` Endpoint:** Prometheus scrapes `/metrics` on a schedule so Grafana can graph request rate, error rate, and latency without any custom log parsing.
- **Application Factory (`create_app()`):** Creating the app inside a function instead of only at module top level lets tests create isolated app instances and isolated Prometheus registries without global state collisions.

## 3. How It Works
1. Every HTTP request enters Flask's `@app.before_request` hook, which records a high-precision timer (`time.perf_counter()`).
2. The route handler (`/`, `/health`, `/ready`) runs and returns JSON + an HTTP status code.
3. `@app.after_request` calculates elapsed latency, increments `http_requests_total{method,endpoint,status}`, observes latency in `http_request_duration_seconds`, and writes one JSON log line to `stdout`.
4. Prometheus calls `GET /metrics`, which outputs all registered counters, histograms, and gauges in Prometheus text format.

## 4. Important Commands
```bash
# Create virtual environment and install dev dependencies
cd cloudops-app
python3 -m venv .venv
source .venv/bin/activate
pip install -r requirements-dev.txt

# Run unit tests
pytest -v

# Run local API server
python -m src.app

# Scan for hardcoded secrets and vulnerable dependencies before pushing
gitleaks dir cloudops-app
trivy fs --scanners vuln,misconfig,secret --skip-dirs cloudops-app/.venv cloudops-app
```

## 5. Common Errors & How We Fixed Them
1. **Error:** `Duplicated timeseries in CollectorRegistry` when multiple tests call `create_app()`.
   - **Fix:** Give each `create_app()` call its own `CollectorRegistry()` instance and pass it to `generate_latest(registry)`.
2. **Error:** `pip install` failed inside a sandboxed/offline shell (`getaddrinfo failed`).
   - **Fix:** Ensure network access is available when installing PyPI packages, and pin exact package versions in `requirements.txt` so builds stay predictable.
3. **Error:** Gunicorn fails on Windows (`ModuleNotFoundError: No module named 'fcntl'`).
   - **Fix:** Use `python -m src.app` for local Windows development and run `gunicorn` inside Linux (Ubuntu WSL2 / Docker container).

## 6. Five Interview Questions and Answers

**Q1: What is the difference between a `/health` (liveness) endpoint and a `/ready` (readiness) endpoint in Kubernetes?**
- **A:** Liveness (`/health`) tells Kubernetes whether the process is deadlocked and needs a container restart. Readiness (`/ready`) tells Kubernetes whether the pod is ready to receive Service traffic (for example, while warming up or if a dependency is temporarily unavailable) without killing the pod.

**Q2: Why do microservices emit structured JSON logs to `stdout` instead of writing to a log file inside the container?**
- **A:** Containers are ephemeral—files inside them disappear when pods restart. Writing JSON to `stdout` lets Docker, Kubernetes, Fluent Bit, and CloudWatch Logs collect and search every field (`status`, `duration_ms`, `path`) automatically.

**Q3: Why should you pin exact versions (like `Flask==3.1.3`) in `requirements.txt`?**
- **A:** Unpinned dependencies can pull unexpected breaking or vulnerable releases during CI or Docker builds. Pinning ensures every developer, CI runner, and production container runs the exact same tested code.

**Q4: Why do we separate `requirements.txt` and `requirements-dev.txt`?**
- **A:** Production containers only need runtime libraries (`Flask`, `gunicorn`, `prometheus-client`). Excluding test frameworks like `pytest` reduces image size, speeds up deployments, and minimizes CVEs found by Trivy.

**Q5: Why should developers work on feature branches and Pull Requests instead of pushing directly to `main`?**
- **A:** Feature branches + PRs allow CI tests, Gitleaks secret scans, Trivy scans, and peer code reviews to block broken or insecure code *before* it reaches `main` and triggers deployments.

## 7. What I Should Remember
- Always write unit tests for both the **happy path** (`200`) and **failure path** (`503`, `404`).
- Never store secrets in code or commit `.venv/` or `.env` files to Git.
- Always test locally and run secret/vulnerability scans before pushing to GitHub.
