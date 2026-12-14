#!/usr/bin/env bash
set -euo pipefail

LAB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SKIP_TERRAFORM=false

if [[ "${1:-}" == "--skip-terraform" ]]; then
  SKIP_TERRAFORM=true
fi

if [ "$SKIP_TERRAFORM" = false ]; then
  echo "=== [1/5] Provisioning AKS cluster (aks-kestrelops-54 in denmarkeast) via Terraform ==="
  cd "$LAB_DIR/terraform"
  terraform init -upgrade
  terraform apply -auto-approve

  echo "=== [2/5] Fetching AKS credentials ==="
  az aks get-credentials --resource-group rg-k8s-troubleshoot-54 --name aks-kestrelops-54 --overwrite-existing
else
  echo "=== [1-2/5] Skipping Terraform (--skip-terraform) ==="
fi

echo "=== [3/5] Waiting for ingress-nginx LoadBalancer external IP ==="
for i in $(seq 1 40); do
  INGRESS_IP="$(kubectl get svc -n ingress-nginx ingress-nginx-controller -o jsonpath='{.status.loadBalancer.ingress[0].ip}' 2>/dev/null || true)"
  if [ -n "$INGRESS_IP" ]; then
    echo "ingress-nginx External IP: $INGRESS_IP"
    break
  fi
  sleep 5
done

echo "=== [4/5] Configuring dedicated batch node label and taint ==="
BATCH_NODE="$(kubectl get nodes -o jsonpath='{.items[0].metadata.name}')"
kubectl label node "$BATCH_NODE" pool=batch --overwrite
kubectl taint node "$BATCH_NODE" pool=batch:NoSchedule --overwrite

echo "=== [5/5] Deploying KestrelOps v1.0 (blind-mode) via Helm ==="
helm upgrade --install kestrelops "$LAB_DIR/helm/kestrelops" --wait=false

echo ""
echo "Setup complete! Run './check.sh' to inspect current platform health."
