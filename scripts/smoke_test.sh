#!/usr/bin/env bash
# Checks a running demo-app release: health, secret delivery and metrics. Used by up.sh and by CI.
# Usage: ./scripts/smoke_test.sh [namespace=demo-dev]
set -euo pipefail
NS="${1:-demo-dev}"
PORT="${SMOKE_PORT:-18080}"

kubectl -n "$NS" rollout status deploy/demo-app --timeout=120s
kubectl -n "$NS" port-forward svc/demo-app "${PORT}:80" >/dev/null 2>&1 &
PF_PID=$!
trap 'kill $PF_PID 2>/dev/null || true' EXIT

for _ in $(seq 1 30); do curl -fs "localhost:${PORT}/healthz" >/dev/null 2>&1 && break; sleep 1; done

check() { # name, path, expected substring
  local body
  body="$(curl -s "localhost:${PORT}$2" || true)"
  if [[ "$body" == *"$3"* ]]; then echo "OK   $1"; else echo "FAIL $1: $body"; return 1; fi
}
check "healthz"      /healthz      '"status":"ok"'
check "secret-check" /secret-check '"secret_readable":true'
check "metrics"      /metrics      'http_requests_total'
echo "Smoke test passed in ${NS}"
