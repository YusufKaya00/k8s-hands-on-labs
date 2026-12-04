#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

echo "[*] Destroying StratoFlow v1.0 Kind cluster via Terraform..."
terraform -chdir="$SCRIPT_DIR/terraform" destroy -auto-approve
echo "[+] Cleanup complete."
