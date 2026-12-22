#!/usr/bin/env bash
set -euo pipefail

LAB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

echo "=== Destroying AKS cluster (aks-valkyrmesh-57) via Terraform ==="
cd "$LAB_DIR/terraform"
terraform destroy -auto-approve
echo "Cleanup complete."
