#!/usr/bin/env bash
# Runs once when the Codespace is created: installs kind (kubectl, helm and terraform come from devcontainer features; python3 is in the base image).
set -euo pipefail

KIND_VERSION="v0.29.0"
ARCH="$(uname -m)"; case "$ARCH" in x86_64) ARCH=amd64;; aarch64|arm64) ARCH=arm64;; esac

curl -fsSLo /tmp/kind "https://kind.sigs.k8s.io/dl/${KIND_VERSION}/kind-linux-${ARCH}"
sudo install -m 0755 /tmp/kind /usr/local/bin/kind
rm -f /tmp/kind

chmod +x scripts/*.sh scripts/*.py

echo
kind version
kubectl version --client
helm version --short
terraform version | head -1
echo
echo "Listo. Siguiente paso: ./scripts/up.sh"
