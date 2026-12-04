#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"

echo "[*] Restoring StratoFlow v1.0 initial broken manifests..."
rm -rf "$LAB_DIR/helm/stratoflow"
cp -r "$SCRIPT_DIR/helm/stratoflow" "$LAB_DIR/helm/stratoflow"
cp "$SCRIPT_DIR/values-broken.yaml" "$LAB_DIR/helm/stratoflow/values.yaml"

echo "[*] Re-applying worker node taint and redeploying broken Helm release..."
WORKER_NODE="$(kubectl get nodes --selector='!node-role.kubernetes.io/control-plane' -o jsonpath='{.items[0].metadata.name}')"
kubectl label node "$WORKER_NODE" workload=edge --overwrite
kubectl taint node "$WORKER_NODE" dedicated=strato-edge:NoSchedule --overwrite

kubectl delete statefulset cache-store -n strato-core --ignore-not-found
kubectl delete pvc metrics-pvc -n strato-ops --ignore-not-found

helm upgrade --install stratoflow "$LAB_DIR/helm/stratoflow" \
  -f "$LAB_DIR/helm/stratoflow/values.yaml" --wait=false

echo "[+] Lab reset to initial broken state. Run ./check.sh to verify."
