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

echo "[*] Configuring worker node labels and taint..."
kubectl taint nodes --all node-role.kubernetes.io/control-plane- 2>/dev/null || true
WORKER_NODE="$(kubectl get nodes --selector='!node-role.kubernetes.io/control-plane' -o jsonpath='{.items[0].metadata.name}')"
kubectl label node "$WORKER_NODE" workload=edge --overwrite
kubectl taint node "$WORKER_NODE" dedicated=strato-edge:NoSchedule --overwrite

echo "[*] Deploying StratoFlow v1.0..."
helm upgrade --install stratoflow "$SCRIPT_DIR/helm/stratoflow" \
  -f "$SCRIPT_DIR/helm/stratoflow/values.yaml" --wait=false

echo "[+] Setup complete. Run ./check.sh to inspect current status."
