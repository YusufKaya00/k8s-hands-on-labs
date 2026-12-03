#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SKIP_TERRAFORM=false

for arg in "$@"; do
  case "$arg" in
    --skip-terraform) SKIP_TERRAFORM=true ;;
  esac
done

if [ "$SKIP_TERRAFORM" = false ]; then
  echo "[*] Provisioning Kind cluster via Terraform..."
  terraform -chdir="$SCRIPT_DIR/terraform" init
  terraform -chdir="$SCRIPT_DIR/terraform" apply -auto-approve

  echo "[*] Installing Calico CNI for NetworkPolicy enforcement..."
  kubectl apply -f https://raw.githubusercontent.com/projectcalico/calico/v3.27.3/manifests/calico.yaml
  kubectl rollout status daemonset/calico-node -n kube-system --timeout=180s

  echo "[*] Installing ingress-nginx controller..."
  kubectl apply -f https://raw.githubusercontent.com/kubernetes/ingress-nginx/controller-v1.11.3/deploy/static/provider/kind/deploy.yaml
  kubectl wait --namespace ingress-nginx \
    --for=condition=ready pod \
    --selector=app.kubernetes.io/component=controller \
    --timeout=180s
fi

echo "[*] Deploying PulseGrid v1.0..."
helm upgrade --install pulsegrid "$SCRIPT_DIR/helm/pulsegrid" \
  -f "$SCRIPT_DIR/helm/pulsegrid/values.yaml" --wait=false

echo "[+] Setup complete. Run ./check.sh to inspect current status."
