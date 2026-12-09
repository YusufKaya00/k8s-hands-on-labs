#!/usr/bin/env bash
set -euo pipefail

BROKEN_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

echo "=== Resetting PulseGrid v1.0 (k8-troubleshoot-51) to initial broken state ==="
helm upgrade --install pulsegrid "$BROKEN_DIR/helm/pulsegrid" -f "$BROKEN_DIR/values-broken.yaml" --wait=false

echo "=== Removing user-created RBAC objects for auditor-sa (if any) ==="
kubectl delete role,rolebinding -n pg-core -l app.kubernetes.io/part-of=pulsegrid --ignore-not-found=true >/dev/null 2>&1 || true

echo "Reset complete! Run './check.sh' to verify broken baseline."
