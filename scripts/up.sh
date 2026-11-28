#!/usr/bin/env bash
# Builds the whole lab in a single command (idempotent: run it again any time).
#   kind cluster -> demo-app image -> Prometheus/Grafana -> secrets -> demo-app in demo-dev and demo-prod
set -euo pipefail
cd "$(dirname "$0")/.."

CLUSTER="sre-lab"
IMAGE="demo-app:local"
KPS_VERSION="79.0.0" # kube-prometheus-stack chart version (pinned for reproducibility)

step() { printf '\n\033[1;34m>> %s\033[0m\n' "$*"; }

step "1/6 Cluster de Kubernetes local (kind)"
if kind get clusters 2>/dev/null | grep -qx "$CLUSTER"; then
  echo "El cluster ${CLUSTER} ya existe, lo reutilizo."
else
  kind create cluster --config kind/cluster.yaml --wait 180s
fi
kubectl config use-context "kind-${CLUSTER}" >/dev/null

step "2/6 Construir la imagen de la app y cargarla en el cluster"
docker build -t "$IMAGE" app
kind load docker-image "$IMAGE" --name "$CLUSTER"

step "3/6 Prometheus + Grafana + Alertmanager (puede tardar 3-5 minutos)"
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts --force-update >/dev/null
helm repo update prometheus-community >/dev/null
GRAFANA_PASSWORD="$(kubectl -n monitoring get secret kube-prometheus-stack-grafana -o jsonpath='{.data.admin-password}' 2>/dev/null | base64 -d || true)"
GRAFANA_PASSWORD="${GRAFANA_PASSWORD:-$(openssl rand -hex 12)}"
helm upgrade --install kube-prometheus-stack prometheus-community/kube-prometheus-stack \
  --version "$KPS_VERSION" --namespace monitoring --create-namespace \
  -f monitoring/kube-prometheus-stack-values.yaml \
  --set grafana.adminPassword="$GRAFANA_PASSWORD" \
  --wait --timeout 10m
kubectl apply -f monitoring/dashboard-configmap.yaml

for ENV in dev prod; do
  NS="demo-${ENV}"
  step "$([ "$ENV" = dev ] && echo 4 || echo 5)/6 Desplegar demo-app en ${NS}"
  kubectl create namespace "$NS" --dry-run=client -o yaml | kubectl apply -f -
  # The secret value is generated here and never stored in Git (same idea as Secret Manager on GCP)
  if ! kubectl -n "$NS" get secret app-api-key >/dev/null 2>&1; then
    kubectl -n "$NS" create secret generic app-api-key --from-literal=api-key="$(openssl rand -hex 16)"
  fi
  helm upgrade --install demo-app helm/demo-app --namespace "$NS" \
    -f "helm/demo-app/values-${ENV}.yaml" \
    --set image.repository="${IMAGE%:*}" --set image.tag="${IMAGE##*:}" \
    --wait --timeout 5m
done

step "6/6 Prueba rapida"
./scripts/smoke_test.sh demo-dev

cat <<OUT

========================================================================
 TODO LISTO
 Grafana:     ./scripts/open.sh grafana     (usuario: admin  contrasena: ${GRAFANA_PASSWORD})
 Prometheus:  ./scripts/open.sh prometheus
 La app:      ./scripts/open.sh app
 Ver pods:    kubectl get pods -A
========================================================================
OUT
