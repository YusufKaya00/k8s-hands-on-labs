#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

echo "=== Resetting KestrelOps v1.0 to initial broken state ==="
BATCH_NODE="$(kubectl get nodes -o jsonpath='{.items[0].metadata.name}')"
kubectl label node "$BATCH_NODE" pool=batch --overwrite
kubectl taint node "$BATCH_NODE" pool=batch:NoSchedule --overwrite

kubectl delete statefulset shard-store -n ko-data --ignore-not-found
kubectl delete pvc archive-pvc -n ko-batch --ignore-not-found
helm upgrade --install kestrelops "$SCRIPT_DIR/helm/kestrelops" -f "$SCRIPT_DIR/values-broken.yaml" --wait=false
echo "Reset complete! Run '../check.sh' to verify."
