"""Small demo service used to exercise the platform: metrics, health, secret access, chaos endpoints."""
import logging
import os
import signal
import threading
import time

from flask import Flask, Response, jsonify, request
from prometheus_client import CONTENT_TYPE_LATEST, Counter, Histogram, generate_latest

app = Flask(__name__)
logging.basicConfig(level=logging.INFO, format='{"severity":"%(levelname)s","message":"%(message)s"}')
log = logging.getLogger("demo-app")

APP_ENV = os.getenv("APP_ENV", "local")
# Kubernetes Secret mounted as a read-only file (on GCP this would be Secret Manager via Workload Identity)
SECRET_FILE = os.getenv("SECRET_FILE", "/etc/app-secret/api-key")
CHAOS_ENABLED = os.getenv("CHAOS_ENABLED", "false").lower() == "true"

REQUESTS = Counter("http_requests_total", "HTTP requests", ["method", "path", "status"])
LATENCY = Histogram("http_request_duration_seconds", "HTTP request latency in seconds", ["path"])


@app.before_request
def _start_timer():
    request._started = time.perf_counter()


@app.after_request
def _record(response):
    path = request.url_rule.rule if request.url_rule else "unmatched"
    if path != "/metrics":
        REQUESTS.labels(request.method, path, str(response.status_code)).inc()
        LATENCY.labels(path).observe(time.perf_counter() - request._started)
    return response


@app.get("/")
def index():
    return jsonify(service="demo-app", env=APP_ENV, chaos=CHAOS_ENABLED)


@app.get("/healthz")
def healthz():
    return jsonify(status="ok")


@app.get("/secret-check")
def secret_check():
    """Proves the secret is delivered to the pod. Never returns the secret value."""
    try:
        with open(SECRET_FILE, "rb") as fh:
            value = fh.read().strip()
        if not value:
            raise ValueError("empty secret")
        return jsonify(secret_readable=True, length=len(value))
    except Exception as exc:  # noqa: BLE001
        log.error("secret access failed: %s", type(exc).__name__)
        return jsonify(secret_readable=False, error=type(exc).__name__), 500


@app.get("/metrics")
def metrics():
    return Response(generate_latest(), mimetype=CONTENT_TYPE_LATEST)


# ---- Chaos endpoints for incident drills (disabled unless CHAOS_ENABLED=true) ----
@app.get("/chaos/error")
def chaos_error():
    if not CHAOS_ENABLED:
        return jsonify(error="chaos disabled"), 404
    return jsonify(error="injected failure"), 500


@app.get("/chaos/slow")
def chaos_slow():
    if not CHAOS_ENABLED:
        return jsonify(error="chaos disabled"), 404
    time.sleep(float(request.args.get("seconds", "2")))
    return jsonify(status="slow ok")


@app.get("/chaos/crash")
def chaos_crash():
    if not CHAOS_ENABLED:
        return jsonify(error="chaos disabled"), 404
    log.error("crash requested, stopping the container")
    # os._exit() here would only kill the gunicorn worker and the master would respawn it silently,
    # so the container would never restart. Stop the gunicorn master (our parent, PID 1 in the container).
    os.kill(os.getppid(), signal.SIGINT)
    threading.Timer(0.5, os._exit, args=(1,)).start()  # make sure the worker dies too
    return jsonify(status="crashing"), 500
