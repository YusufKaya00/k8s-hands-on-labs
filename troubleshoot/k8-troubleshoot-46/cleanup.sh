#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

echo "[*] Uninstalling FluxMesh Helm release..."
helm uninstall fluxmesh --ignore-not-found=true || true

echo "[*] Destroying Kind cluster via Terraform..."
terraform -chdir="$SCRIPT_DIR/terraform" destroy -auto-approve || true

echo "[+] Cleanup complete."
