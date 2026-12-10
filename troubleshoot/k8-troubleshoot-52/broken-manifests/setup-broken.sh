#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

echo "=== Resetting VectorMesh v1.0 to initial broken state ==="
kubectl delete sts shard -n vm-data --ignore-not-found
helm upgrade --install vectormesh "$SCRIPT_DIR/helm/vectormesh" -f "$SCRIPT_DIR/values-broken.yaml" --wait=false
echo "Reset complete! Run '../check.sh' to verify."
