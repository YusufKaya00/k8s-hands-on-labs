#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

echo "=== Resetting HeliosGrid v1.0 to initial broken state ==="
kubectl delete role,rolebinding -n hg-core -l app.kubernetes.io/part-of=heliosgrid-rbac --ignore-not-found >/dev/null 2>&1 || true
kubectl delete role hg-core-service-reader -n hg-core --ignore-not-found >/dev/null 2>&1 || true
kubectl delete rolebinding hg-core-service-reader-binding -n hg-core --ignore-not-found >/dev/null 2>&1 || true
kubectl delete clusterrole hg-node-reader --ignore-not-found >/dev/null 2>&1 || true
kubectl delete clusterrolebinding hg-node-reader-binding --ignore-not-found >/dev/null 2>&1 || true
kubectl delete statefulset snapshot-store -n hg-data --ignore-not-found >/dev/null 2>&1 || true
kubectl delete pvc snapshot-pvc -n hg-data --ignore-not-found >/dev/null 2>&1 || true

helm upgrade --install heliosgrid "$SCRIPT_DIR/helm/heliosgrid" -f "$SCRIPT_DIR/values-broken.yaml" --wait=false
echo "Reset complete! Run '../check.sh' to verify."
