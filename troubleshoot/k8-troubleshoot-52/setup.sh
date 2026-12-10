#!/usr/bin/env bash
set -euo pipefail

LAB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SKIP_TERRAFORM=false

if [[ "${1:-}" == "--skip-terraform" ]]; then
  SKIP_TERRAFORM=true
fi

if [ "$SKIP_TERRAFORM" = false ]; then
  echo "=== [1/4] Provisioning AKS cluster (aks-vectormesh-52 in denmarkeast) via Terraform ==="
  cd "$LAB_DIR/terraform"
  terraform init -upgrade
  terraform apply -auto-approve

  echo "=== [2/4] Fetching AKS credentials ==="
  az aks get-credentials --resource-group rg-k8s-troubleshoot-52 --name aks-vectormesh-52 --overwrite-existing
else
  echo "=== [1-2/4] Skipping Terraform (--skip-terraform) ==="
fi

echo "=== [3/4] Waiting for ingress-nginx LoadBalancer external IP ==="
for i in $(seq 1 40); do
  INGRESS_IP="$(kubectl get svc -n ingress-nginx ingress-nginx-controller -o jsonpath='{.status.loadBalancer.ingress[0].ip}' 2>/dev/null || true)"
  if [ -n "$INGRESS_IP" ]; then
    echo "ingress-nginx External IP: $INGRESS_IP"
    break
  fi
  sleep 5
done

echo "=== [4/4] Deploying VectorMesh v1.0 (broken blind-mode) via Helm ==="
helm upgrade --install vectormesh "$LAB_DIR/helm/vectormesh" --wait=false

echo ""
echo "Setup complete! Run './check.sh' to inspect current platform health."
