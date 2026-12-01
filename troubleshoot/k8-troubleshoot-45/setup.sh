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

WORKER_NODE=$(kubectl get nodes -l '!node-role.kubernetes.io/control-plane' -o jsonpath='{.items[-1].metadata.name}' 2>/dev/null || true)
if [ -n "$WORKER_NODE" ]; then
  echo "[*] Applying dedicated=ops:NoSchedule taint on worker node: $WORKER_NODE"
  kubectl label node "$WORKER_NODE" grid-ops-node=true --overwrite
  kubectl taint node "$WORKER_NODE" dedicated=ops:NoSchedule --overwrite
fi

echo "[*] Deploying NexusGrid v1.0 (initial broken state)..."
helm upgrade --install nexusgrid "$SCRIPT_DIR/helm/nexusgrid" \
  -f "$SCRIPT_DIR/helm/nexusgrid/values.yaml" --wait=false

echo "[+] Setup complete. Run ./check.sh to inspect current status."
