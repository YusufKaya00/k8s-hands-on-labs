#!/usr/bin/env bash
set -euo pipefail

SHOW_HINTS=false
if [[ "${1:-}" == "--hints" ]]; then
  SHOW_HINTS=true
fi

PASS=0
FAIL=0

ok()   { echo "  [PASS] $1"; PASS=$((PASS + 1)); }
fail() { echo "  [FAIL] $1"; FAIL=$((FAIL + 1)); }
hint() { if [ "$SHOW_HINTS" = true ]; then echo "         Hint: $1"; fi; }

INGRESS_IP="$(kubectl get svc -n ingress-nginx ingress-nginx-controller -o jsonpath='{.status.loadBalancer.ingress[0].ip}' 2>/dev/null || true)"
LB_IP="$(kubectl get svc -n np-edge webhook-relay-svc -o jsonpath='{.status.loadBalancer.ingress[0].ip}' 2>/dev/null || true)"

echo "=== NovaPay v1.0 Health Check (AKS) ==="
echo "Ingress IP : ${INGRESS_IP:-<pending>}"
echo "Webhook LB : ${LB_IP:-<pending>}"
echo ""

# Chain 1: Direct Ingress -> checkout-api
if [ -n "$INGRESS_IP" ] && curl -sS --max-time 5 -H "Host: novapay.local" "http://${INGRESS_IP}/checkout/status" 2>/dev/null | grep -q '"status": "ok"'; then
  ok "Chain 1: Ingress http://novapay.local/checkout/status responds healthy"
else
  fail "Chain 1: Ingress http://novapay.local/checkout/status is not healthy"
  hint "Inspect checkout-api pod events/Secret keys and checkout-ingress pathType in np-edge."
fi

# Chain 2: Azure LoadBalancer -> webhook-relay
if [ -n "$LB_IP" ] && curl -sS --max-time 5 "http://${LB_IP}/" 2>/dev/null | grep -q '"service": "webhook-relay"'; then
  ok "Chain 2: Azure LoadBalancer webhook-relay-svc responds healthy"
else
  fail "Chain 2: Azure LoadBalancer webhook-relay-svc is not reachable"
  hint "Check why webhook-relay pod is Pending (nodeSelector) and verify webhook-relay-svc targetPort vs container port name."
fi

# Chain 3: payment-api -> fraud-svc (cross-namespace)
if [ -n "$INGRESS_IP" ] && curl -sS --max-time 5 -H "Host: novapay.local" "http://${INGRESS_IP}/pay/health" 2>/dev/null | grep -q '"fraud": "allow"'; then
  ok "Chain 3: payment-api -> fraud-svc cross-namespace call succeeds"
else
  fail "Chain 3: payment-api -> fraud-svc call fails"
  hint "Check fraud-svc Endpoints/selector and fraud-ingress-netpol namespaceSelector in np-ledger."
fi

# Chain 4: settlement-worker (Azure Disk PVC + readOnlyRootFilesystem)
if kubectl logs -n np-ledger deploy/settlement-worker --tail=10 2>/dev/null | grep -q 'SETTLEMENT_OK'; then
  ok "Chain 4: settlement-worker writes state and Azure Disk log"
else
  fail "Chain 4: settlement-worker is not writing SETTLEMENT_OK"
  hint "Check settlement-pvc accessModes for Azure Disk (managed-csi) and /tmp emptyDir mount under readOnlyRootFilesystem."
fi

# Chain 5: quota-reporter (LimitRange + RBAC)
if kubectl logs -n np-ops deploy/quota-reporter --tail=10 2>/dev/null | grep -q 'REPORTER_OK'; then
  ok "Chain 5: quota-reporter lists cluster namespaces"
else
  fail "Chain 5: quota-reporter is not reporting REPORTER_OK"
  hint "Check ReplicaSet events against ops-limitrange and whether namespaces require ClusterRole/ClusterRoleBinding."
fi

echo ""
echo "=== Zero-Cheat Governance Checks ==="
if kubectl get networkpolicy -n np-ledger fraud-ingress-netpol >/dev/null 2>&1; then
  ok "Governance: fraud-ingress-netpol still enforced in np-ledger"
else
  fail "Governance: fraud-ingress-netpol was deleted"
fi

RO_FS="$(kubectl get deploy -n np-ledger settlement-worker -o jsonpath='{.spec.template.spec.containers[0].securityContext.readOnlyRootFilesystem}' 2>/dev/null || true)"
if [ "$RO_FS" = "true" ]; then
  ok "Governance: settlement-worker keeps readOnlyRootFilesystem=true"
else
  fail "Governance: settlement-worker readOnlyRootFilesystem was disabled"
fi

if kubectl get limitrange -n np-ops ops-limitrange >/dev/null 2>&1; then
  ok "Governance: ops-limitrange still enforced in np-ops"
else
  fail "Governance: ops-limitrange was deleted"
fi

echo ""
echo "Summary: ${PASS} passed, ${FAIL} failed."
if [ "$FAIL" -gt 0 ]; then
  exit 1
fi
