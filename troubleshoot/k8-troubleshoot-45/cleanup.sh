#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

echo "[*] Cleaning up NexusGrid v1.0..."
helm uninstall nexusgrid -n default >/dev/null 2>&1 || true
kubectl delete ns grid-web grid-data grid-ops --ignore-not-found=true

if [ -f "$SCRIPT_DIR/terraform/terraform.tfstate" ]; then
  terraform -chdir="$SCRIPT_DIR/terraform" destroy -auto-approve
fi

echo "[+] Cleanup complete."
