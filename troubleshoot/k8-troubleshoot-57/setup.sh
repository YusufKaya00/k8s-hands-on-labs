#!/usr/bin/env bash
set -euo pipefail

LAB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SKIP_TERRAFORM=false

if [[ "${1:-}" == "--skip-terraform" ]]; then
  SKIP_TERRAFORM=true
fi

if [ "$SKIP_TERRAFORM" = false ]; then
  echo "=== [1/5] Provisioning AKS cluster (aks-valkyrmesh-57 in denmarkeast) via Terraform ==="
  cd "$LAB_DIR/terraform"
  terraform init -upgrade
  terraform apply -auto-approve

  echo "=== [2/5] Fetching AKS credentials ==="
  az aks get-credentials --resource-group rg-k8s-troubleshoot-57 --name aks-valkyrmesh-57 --overwrite-existing
else
  echo "=== [1-2/5] Skipping Terraform (--skip-terraform) ==="
fi

echo "=== [3/5] Installing Envoy Gateway (Gateway API controller) ==="
helm upgrade --install eg oci://docker.io/envoyproxy/gateway-helm \
  --version v1.3.0 \
  -n envoy-gateway-system \
  --create-namespace \
  --wait \
  --timeout 5m

kubectl wait --for=condition=Established crd/gateways.gateway.networking.k8s.io crd/httproutes.gateway.networking.k8s.io crd/referencegrants.gateway.networking.k8s.io --timeout=60s

echo "=== [4/5] Waiting for ingress-nginx LoadBalancer external IP ==="
for i in $(seq 1 40); do
  INGRESS_IP="$(kubectl get svc -n ingress-nginx ingress-nginx-controller -o jsonpath='{.status.loadBalancer.ingress[0].ip}' 2>/dev/null || true)"
  if [ -n "$INGRESS_IP" ]; then
    echo "ingress-nginx External IP: $INGRESS_IP"
    break
  fi
  sleep 5
done

echo "=== [5/5] Deploying ValkyrMesh v1.0 (blind-mode) via Helm ==="
helm upgrade --install valkyrmesh "$LAB_DIR/helm/valkyrmesh" --wait=false
sleep 3
kubectl delete pod -n vm-ops -l app=mesh-auditor --ignore-not-found >/dev/null 2>&1 || true

echo "Waiting for Gateway API LoadBalancer external IP..."
for i in $(seq 1 40); do
  GW_IP="$(kubectl get gateway valkyr-gw -n vm-edge -o jsonpath='{.status.addresses[0].value}' 2>/dev/null || true)"
  if [ -n "$GW_IP" ]; then
    echo "Gateway API External IP: $GW_IP"
    break
  fi
  sleep 5
done

echo ""
echo "Setup complete! Run './check.sh' to inspect current platform health."
