#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

echo "=== Resetting NovaRelay v1.0 to initial broken state ==="
kubectl delete pvc compactor-pvc -n nr-jobs --ignore-not-found
helm upgrade --install novarelay "$SCRIPT_DIR/helm/novarelay" -f "$SCRIPT_DIR/values-broken.yaml" --wait=false
echo "Reset complete! Run '../check.sh' to verify."
