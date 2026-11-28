#!/usr/bin/env bash
# Opens a tunnel (port-forward) to a service. Codespaces shows a pop-up "Open in Browser".
# Usage: ./scripts/open.sh grafana|prometheus|alertmanager|app [namespace-for-app]
set -euo pipefail
case "${1:-}" in
  grafana)      NS=monitoring; SVC=kube-prometheus-stack-grafana; PORTS=3000:80 ;;
  prometheus)   NS=monitoring; SVC=kube-prometheus-stack-prometheus; PORTS=9090:9090 ;;
  alertmanager) NS=monitoring; SVC=kube-prometheus-stack-alertmanager; PORTS=9093:9093 ;;
  app)          NS="${2:-demo-dev}"; SVC=demo-app; PORTS=8080:80 ;;
  *) echo "uso: $0 grafana|prometheus|alertmanager|app [namespace]"; exit 1 ;;
esac
echo "Abriendo ${SVC} (${NS}) en http://localhost:${PORTS%%:*}  -  Ctrl+C para cerrar"
exec kubectl -n "$NS" port-forward "svc/${SVC}" "$PORTS"
