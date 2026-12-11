# syntax=docker/dockerfile:1
# --- build stage: install dependencies into a virtualenv ---
FROM python:3.12-alpine AS build
WORKDIR /build
RUN python -m venv /venv
COPY requirements.txt .
# Variant: AWS S3 + PostgreSQL, no ClickHouse. The app imports storage/analytics drivers lazily,
# so the GCS, ClickHouse and MySQL clients are left out of the image (tests still use the full list).
RUN grep -vE '^(google-cloud-storage|clickhouse-connect|PyMySQL)==' requirements.txt > runtime.txt \
 && /venv/bin/pip install --no-cache-dir -r runtime.txt \
 && /venv/bin/pip uninstall -y pip setuptools \
 && find /venv -depth \( -name __pycache__ -o -name tests -o -name '*.pyc' \) -exec rm -rf {} +

# --- runtime stage: only the venv + the app, running as non-root ---
# Alpine instead of slim: 179 MB -> ~50 MB base; all runtime deps ship musllinux wheels.
FROM python:3.12-alpine
# pick up Alpine security fixes newer than the base image (keeps Trivy green)
RUN apk upgrade --no-cache
ENV PATH="/venv/bin:$PATH" \
    PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1
RUN adduser -D -u 10001 app
WORKDIR /app
COPY --from=build /venv /venv
COPY app ./app
RUN mkdir -p /app/data/uploads && chown -R app:app /app/data
USER app
EXPOSE 8000
HEALTHCHECK --interval=15s --timeout=3s --start-period=20s --retries=3 \
  CMD python -c "import urllib.request; urllib.request.urlopen('http://127.0.0.1:8000/healthz', timeout=2)" || exit 1
CMD ["uvicorn", "app.main:app", "--host", "0.0.0.0", "--port", "8000", "--timeout-graceful-shutdown", "10"]
