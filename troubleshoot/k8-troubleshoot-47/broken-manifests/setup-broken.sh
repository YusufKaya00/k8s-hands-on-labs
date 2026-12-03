#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"

echo "[*] Resetting Helm chart and values to initial broken state..."
rm -rf "$LAB_DIR/helm/pulsegrid"
cp -R "$SCRIPT_DIR/helm/pulsegrid" "$LAB_DIR/helm/pulsegrid"
cp "$SCRIPT_DIR/values-broken.yaml" "$LAB_DIR/helm/pulsegrid/values.yaml"

echo "[*] Re-applying broken release..."
helm upgrade --install pulsegrid "$LAB_DIR/helm/pulsegrid" \
  -f "$LAB_DIR/helm/pulsegrid/values.yaml" --wait=false

echo "[+] Lab reset to initial broken state. Run ./check.sh to verify."
