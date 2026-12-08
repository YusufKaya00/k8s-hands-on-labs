#!/usr/bin/env bash
set -euo pipefail

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

echo "=== Resetting NovaPay v1.0 to initial broken state ==="
kubectl delete pvc -n np-ledger settlement-pvc --ignore-not-found=true
kubectl delete clusterrole reporter-role --ignore-not-found=true
kubectl delete clusterrolebinding reporter-rb --ignore-not-found=true
helm upgrade --install novapay "$DIR/helm/novapay" -f "$DIR/values-broken.yaml" --wait=false
echo "Reset complete! Run '../check.sh' to verify broken state."
