#!/usr/bin/env bash
# Self-service environment request: validate -> namespace (owner + TTL) -> secret -> Helm release.
# Usage: ./scripts/new_env.sh <name> [ttl_hours=24] [owner=$USER]
# Reuses the image already running (and validated) in demo-dev.
set -euo pipefail
cd "$(dirname "$0")/.."

NAME="${1:?uso: new_env.sh <nombre> [horas_de_vida] [propietario]}"
TTL_HOURS="${2:-24}"
OWNER="${3:-${USER:-unknown}}"
NS="demo-${NAME}"

# --- validation / governance ---
[[ "$NAME" =~ ^[a-z0-9]([a-z0-9-]{0,18}[a-z0-9])?$ ]] || { echo "nombre no valido (a-z, 0-9, -, maximo 20)"; exit 1; }
case "$NAME" in dev|prod) echo "nombre reservado: $NAME"; exit 1;; esac
if ! [[ "$TTL_HOURS" =~ ^[0-9]+$ ]] || (( TTL_HOURS < 1 || TTL_HOURS > 168 )); then echo "horas_de_vida debe ser 1..168"; exit 1; fi

EXPIRES="$(date -u -d "+${TTL_HOURS} hours" +%Y-%m-%dT%H:%M:%SZ)"
OWNER_LABEL="$(printf '%s' "${OWNER//[^a-zA-Z0-9_.-]/_}" | cut -c1-63)"

IMAGE_FULL="$(kubectl -n demo-dev get deploy demo-app -o jsonpath='{.spec.template.spec.containers[0].image}')"
IMAGE_REPO="${IMAGE_FULL%:*}"
IMAGE_TAG="${IMAGE_FULL##*:}"

echo ">> Creando ${NS} (propietario=${OWNER_LABEL}, caduca ${EXPIRES})"
kubectl create namespace "$NS" --dry-run=client -o yaml | kubectl apply -f -
kubectl label namespace "$NS" managed-by=new-env "owner=${OWNER_LABEL}" --overwrite
kubectl annotate namespace "$NS" "expires-at=${EXPIRES}" --overwrite

kubectl -n "$NS" get secret app-api-key >/dev/null 2>&1 || \
  kubectl -n "$NS" create secret generic app-api-key --from-literal=api-key="$(openssl rand -hex 16)"

helm upgrade --install demo-app helm/demo-app --namespace "$NS" -f helm/demo-app/values-dev.yaml \
  --set image.repository="$IMAGE_REPO" --set image.tag="$IMAGE_TAG" --wait --timeout 5m

echo ">> Listo: kubectl -n ${NS} get pods   (se borra despues de ${EXPIRES} con scripts/cleanup_envs.py --apply)"
