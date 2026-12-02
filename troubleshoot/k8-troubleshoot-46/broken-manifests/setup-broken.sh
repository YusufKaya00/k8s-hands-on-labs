#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"

echo "[*] Restoring initial broken Helm chart and values..."
rm -rf "$LAB_DIR/helm/fluxmesh"
cp -r "$SCRIPT_DIR/helm/fluxmesh" "$LAB_DIR/helm/fluxmesh"
cp "$SCRIPT_DIR/values-broken.yaml" "$LAB_DIR/helm/fluxmesh/values.yaml"

echo "[*] Re-deploying FluxMesh v1.0 in initial broken state..."
helm upgrade --install fluxmesh "$LAB_DIR/helm/fluxmesh" \
  -f "$LAB_DIR/helm/fluxmesh/values.yaml" --wait=false

echo "[+] Lab reset to initial broken state. Run ./check.sh to verify."
