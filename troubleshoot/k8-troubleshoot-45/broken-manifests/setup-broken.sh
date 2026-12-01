#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"

echo "[*] Resetting NexusGrid v1.0 to initial broken state..."
kubectl delete statefulset cache-node -n grid-data --ignore-not-found=true
helm uninstall nexusgrid -n default >/dev/null 2>&1 || true

cp -r "$SCRIPT_DIR/helm/nexusgrid/"* "$LAB_DIR/helm/nexusgrid/"
cp "$SCRIPT_DIR/values-broken.yaml" "$LAB_DIR/helm/nexusgrid/values.yaml"

helm upgrade --install nexusgrid "$LAB_DIR/helm/nexusgrid" \
  -f "$LAB_DIR/helm/nexusgrid/values.yaml" --wait=false

echo "[+] Lab reset to initial broken state."
