#!/usr/bin/env bash
set -euo pipefail

LAB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

echo "=== Destroying AKS cluster and Azure Resource Group (rg-k8s-troubleshoot-51) ==="
cd "$LAB_DIR/terraform"
terraform destroy -auto-approve
echo "Cleanup complete!"
