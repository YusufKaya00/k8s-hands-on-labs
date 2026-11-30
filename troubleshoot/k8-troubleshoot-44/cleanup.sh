#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TF_DIR="${SCRIPT_DIR}/terraform"

echo ">>> Uninstalling StratoPulse Helm release and deleting lab namespaces..."
helm uninstall stratopulse >/dev/null 2>&1 || true
kubectl delete ns pulse-edge pulse-core pulse-jobs --ignore-not-found=true || true

if [[ -d "${TF_DIR}/.terraform" ]]; then
  echo ">>> Destroying Terraform infrastructure..."
  terraform -chdir="$TF_DIR" destroy -auto-approve || true
fi

echo ">>> Cleanup complete."
