#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

echo "=== Resetting ValkyrMesh v1.0 to initial broken state ==="
kubectl delete role,rolebinding -n vm-edge -l app.kubernetes.io/part-of=valkyrmesh-rbac --ignore-not-found >/dev/null 2>&1 || true
kubectl delete role,rolebinding -n vm-data -l app.kubernetes.io/part-of=valkyrmesh-rbac --ignore-not-found >/dev/null 2>&1 || true
kubectl delete clusterrole,clusterrolebinding -l app.kubernetes.io/part-of=valkyrmesh-rbac --ignore-not-found >/dev/null 2>&1 || true
kubectl delete role vm-edge-gateway-reader -n vm-edge --ignore-not-found >/dev/null 2>&1 || true
kubectl delete rolebinding vm-edge-gateway-reader-binding -n vm-edge --ignore-not-found >/dev/null 2>&1 || true
kubectl delete role vm-data-endpointslice-reader -n vm-data --ignore-not-found >/dev/null 2>&1 || true
kubectl delete rolebinding vm-data-endpointslice-reader-binding -n vm-data --ignore-not-found >/dev/null 2>&1 || true
kubectl delete clusterrole vm-gatewayclass-reader --ignore-not-found >/dev/null 2>&1 || true
kubectl delete clusterrolebinding vm-gatewayclass-reader-binding --ignore-not-found >/dev/null 2>&1 || true

helm upgrade --install valkyrmesh "$SCRIPT_DIR/helm/valkyrmesh" -f "$SCRIPT_DIR/values-broken.yaml" --wait=false
sleep 3
kubectl delete pod -n vm-ops -l app=mesh-auditor --ignore-not-found >/dev/null 2>&1 || true
echo "Reset complete! Run '../check.sh' to verify."
