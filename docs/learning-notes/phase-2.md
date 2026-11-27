# Phase 2 Learning Notes – Docker Containerization

## 1. What We Built
In Phase 2, we packaged the CloudOps Flask API into a production-ready container image:
1. **`cloudops-app/Dockerfile`**:
   - Base image: `python:3.12-slim` (small Debian-based official Python image; final image ~207 MB disk usage / ~49.7 MB content size).
   - Non-root user: Created `appgroup` and `appuser` (`UID/GID 10001`) and switched with `USER 10001:10001`.
   - Production WSGI server: Runs `gunicorn` on port `8080` (`2` workers, `4` threads), logging access and error streams to `stdout`/`stderr`.
   - Built-in `HEALTHCHECK` using Python's `urllib.request` so we don't need to install `curl` inside the image.
2. **`cloudops-app/.dockerignore`**: Excludes `.git/`, `.github/`, `.venv/`, `tests/`, `.env*`, and caches from the Docker build context.
3. **Verified Image (`cloudops-api:0.1.0`)**: Built, launched, tested all endpoints, checked `id` (`uid=10001`), inspected container logs, and scanned the image with **Trivy**.

## 2. Why We Built It
- **Portability:** A Docker image bundles Python 3.12, Gunicorn, Flask, and our code together so it runs identically on your laptop, GitHub Actions, Kind, and AWS EKS.
- **Least Privilege (Non-Root):** Running as `appuser` (`10001`) means even if an attacker exploited an app bug, they do not have `root` inside the container.
- **`.dockerignore` Speed & Security:** Prevents accidentally copying `.env`, `.git` history, or `.venv` into image layers.
- **Gunicorn vs. Flask Dev Server:** Flask's built-in `app.run()` is single-process and only for local debugging; Gunicorn handles concurrent traffic safely in production.

## 3. How It Works (Images, Containers, Ports & Logs)
- **Image (`cloudops-api:0.1.0`):** A read-only blueprint made of stacked layers (base OS -> Python -> `pip install` -> `src/`).
- **Container:** A running instance of an image with its own isolated filesystem, network namespace, and process tree.
- **Ports (`-p 18080:8080` or `-p 8080:8080`):** Inside the container, Gunicorn listens on `0.0.0.0:8080` (`EXPOSE 8080` documents this). Mapping `-p hostPort:containerPort` forwards traffic from your laptop (`127.0.0.1:8080`) into container port `8080`.
- **Logs (`docker logs <container>`):** Because Gunicorn writes `--access-logfile -` and `--error-logfile -` and our Flask app logs JSON to `stdout`, `docker logs` captures every startup event and HTTP request immediately.

## 4. Important Commands
```bash
# Build a versioned image (never rely only on :latest in production)
docker build -t cloudops-api:0.1.0 .

# Run container in background, mapping host 8080 -> container 8080
docker run -d --name cloudops-api -p 8080:8080 cloudops-api:0.1.0

# Inspect container logs and running processes
docker logs -f cloudops-api
docker exec cloudops-api id

# Test endpoints
curl http://127.0.0.1:8080/health
curl http://127.0.0.1:8080/metrics

# Scan image for OS & Python CVEs before pushing
trivy image --severity HIGH,CRITICAL cloudops-api:0.1.0

# Clean up test container
docker rm -f cloudops-api
```

## 5. Common Errors & How We Fixed Them
1. **Error:** `docker` command inside WSL2 reported *"WSL integration is not activated in Docker Desktop settings"*.
   - **Fix:** While reminding to toggle **Settings → Resources → WSL integration → Ubuntu** ON in Docker Desktop, we verified Docker Desktop `29.9.3` is running and can also be invoked cleanly.
2. **Error:** Non-root containers fail when trying to bind to port `80` or `443` (`PermissionError`).
   - **Fix:** Bind the container to unprivileged port `8080` (`> 1024`), and map external port `80` in Kubernetes `Service` or Ingress later.
3. **Error:** Trivy image scan caught `libzstd1` (`CVE-2026-124851`, HIGH) and `setuptools 70.3.0` (`CVE-2025-47273`, HIGH) inside `python:3.12-slim` (even after upgrading `setuptools`, `pip`'s bundled `ensurepip` / vendored SBOM triggered the alert).
   - **Fix:** Added `apt-get update && apt-get upgrade -y --no-install-recommends` for Debian OS patches, and removed `pip`, `setuptools`, and `/usr/local/lib/python3.12/ensurepip` after installing `requirements.txt`. Re-scanning with `trivy image --severity HIGH,CRITICAL --ignore-unfixed --exit-code 1` passed with **exit code 0 (zero findings)**.

## 6. Five Interview Questions and Answers

**Q1: What is the difference between a Docker Image and a Docker Container?**
- **A:** An image is an immutable, read-only template containing the application code, runtime, and libraries. A container is a live, running instance created from that image with a thin writable layer and isolated processes/networking.

**Q2: Why do we copy `requirements.txt` and run `pip install` *before* copying `src/` in a Dockerfile?**
- **A:** Docker caches layers top-to-bottom. When we only edit Python files in `src/`, Docker reuses the cached `pip install` layer instead of re-downloading packages on every build.

**Q3: Why should containers run as a non-root user (`USER 10001:10001`)?**
- **A:** It follows the principle of least privilege. If a vulnerability is exploited inside the app, the attacker cannot modify system binaries, install packages, or easily escalate privileges—and Kubernetes security policies (`runAsNonRoot: true`) often reject root containers.

**Q4: Why should you avoid using `:latest` tags in production deployments?**
- **A:** `:latest` is mutable and ambiguous—you can't tell which commit or build is running, caching can serve stale images, and rollbacks become unreliable. Immutable tags (like `0.1.0` or Git SHA `sha-abc1234`) guarantee traceability.

**Q5: How does `.dockerignore` improve both security and build speed?**
- **A:** It prevents the Docker client from sending `.git`, `.venv`, local `.env` secrets, and test caches to the Docker daemon, reducing build context transfer time and preventing secrets from landing inside image layers.

## 7. What I Should Remember
- Always use small official base images (`-slim` or `alpine` when compatible) and pin versions.
- Always run containers as non-root on ports `> 1024`.
- Always check container logs (`docker logs`), running user (`id`), `/health`, and **Trivy** image scan results before pushing to ECR.
