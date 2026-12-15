#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

echo "=== Resetting OrionGate v1.0 to initial broken state ==="
kubectl delete role,rolebinding -n og-edge -l app.kubernetes.io/part-of=oriongate-rbac --ignore-not-found >/dev/null 2>&1 || true
kubectl delete role og-edge-compliance-reader -n og-edge --ignore-not-found >/dev/null 2>&1 || true
kubectl delete rolebinding og-edge-compliance-reader-binding -n og-edge --ignore-not-found >/dev/null 2>&1 || true
kubectl delete clusterrole og-ingressclass-reader --ignore-not-found >/dev/null 2>&1 || true
kubectl delete clusterrolebinding og-ingressclass-reader-binding --ignore-not-found >/dev/null 2>&1 || true

helm upgrade --install oriongate "$SCRIPT_DIR/helm/oriongate" -f "$SCRIPT_DIR/values-broken.yaml" --wait=false
echo "Reset complete! Run '../check.sh' to verify."
