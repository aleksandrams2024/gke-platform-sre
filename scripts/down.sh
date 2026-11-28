#!/usr/bin/env bash
# Deletes the whole local cluster. Nothing to pay for anyway, but it frees the Codespace's CPU and memory.
set -euo pipefail
kind delete cluster --name sre-lab
echo "Cluster borrado. Para volver a crearlo: ./scripts/up.sh"
