#!/usr/bin/env bash
set -euo pipefail
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
kubectl delete pvc -n cm-data audit-pvc --ignore-not-found
helm upgrade --install cloudmesh "$DIR/helm/cloudmesh" --wait=false
echo "Reset to broken state complete."
