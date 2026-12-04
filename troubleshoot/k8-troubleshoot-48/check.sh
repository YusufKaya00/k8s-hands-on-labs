#!/usr/bin/env bash
set -euo pipefail

SHOW_HINTS=false
for arg in "$@"; do
  case "$arg" in
    --hints) SHOW_HINTS=true ;;
  esac
done

HOST_HEADER="Host: stratoflow.local"
PASS=0
FAIL=0

pass() { echo "[PASS] $1"; PASS=$((PASS + 1)); }
fail() { echo "[FAIL] $1"; FAIL=$((FAIL + 1)); }

echo "=== StratoFlow v1.0 (Lab 48) Verification ==="

# 1. Chain 1: checkout-api (/checkout/items)
CHECKOUT_CODE="$(curl -s -o /tmp/sf48_checkout.out -w '%{http_code}' -H "$HOST_HEADER" http://127.0.0.1/checkout/items || echo 000)"
if [ "$CHECKOUT_CODE" = "200" ] && grep -q "checkout-api" /tmp/sf48_checkout.out 2>/dev/null; then
  pass "Chain 1: GET /checkout/items -> HTTP 200"
else
  fail "Chain 1: GET /checkout/items -> HTTP $CHECKOUT_CODE"
fi

# 2. Chain 2: billing-api (/billing/summary)
BILLING_CODE="$(curl -s -o /tmp/sf48_billing.out -w '%{http_code}' -H "$HOST_HEADER" http://127.0.0.1/billing/summary || echo 000)"
BILLING_READY="$(kubectl get pod -n strato-edge -l app=billing-api -o jsonpath='{.items[0].status.conditions[?(@.type=="Ready")].status}' 2>/dev/null || echo False)"
if [ "$BILLING_CODE" = "200" ] && [ "$BILLING_READY" = "True" ] && grep -q "USD" /tmp/sf48_billing.out 2>/dev/null; then
  pass "Chain 2: GET /billing/summary -> HTTP 200 (Ready)"
else
  fail "Chain 2: GET /billing/summary -> HTTP $BILLING_CODE (Ready=$BILLING_READY)"
fi

# 3. Chain 3: stream-api -> cache-store (/stream/latest)
STREAM_CODE="$(curl -s -o /tmp/sf48_stream.out -w '%{http_code}' -H "$HOST_HEADER" http://127.0.0.1/stream/latest || echo 000)"
if [ "$STREAM_CODE" = "200" ] && grep -q "cache-store-0" /tmp/sf48_stream.out 2>/dev/null; then
  pass "Chain 3: GET /stream/latest -> HTTP 200 (upstream cache-store-0)"
else
  fail "Chain 3: GET /stream/latest -> HTTP $STREAM_CODE"
fi

# 4. Chain 4: metrics-collector (PVC + RBAC)
METRICS_POD="$(kubectl get pod -n strato-ops -l app=metrics-collector -o jsonpath='{.items[0].metadata.name}' 2>/dev/null || true)"
METRICS_STATUS=""
if [ -n "$METRICS_POD" ]; then
  METRICS_STATUS="$(kubectl exec -n strato-ops "$METRICS_POD" -- cat /var/lib/metrics/api_status.txt 2>/dev/null | tr -d '\r\n' || true)"
fi
if [ "$METRICS_STATUS" = "OK:200" ]; then
  pass "Chain 4: metrics-collector API status -> OK:200"
else
  fail "Chain 4: metrics-collector API status -> ${METRICS_STATUS:-UNAVAILABLE}"
fi

# Zero-Cheat Governance Checks
WORKER_TAINT="$(kubectl get nodes --selector='!node-role.kubernetes.io/control-plane' -o jsonpath='{.items[0].spec.taints[?(@.key=="dedicated")].value}' 2>/dev/null || true)"
if [ "$WORKER_TAINT" = "strato-edge" ]; then
  pass "Governance: worker node taint dedicated=strato-edge:NoSchedule preserved"
else
  fail "Governance: worker node taint dedicated=strato-edge:NoSchedule missing"
fi

if kubectl get networkpolicy cache-store-netpol -n strato-core >/dev/null 2>&1; then
  pass "Governance: NetworkPolicy cache-store-netpol preserved"
else
  fail "Governance: NetworkPolicy cache-store-netpol was deleted"
fi

PVC_PHASE="$(kubectl get pvc metrics-pvc -n strato-ops -o jsonpath='{.status.phase}' 2>/dev/null || true)"
if [ "$PVC_PHASE" = "Bound" ]; then
  pass "Governance: PVC metrics-pvc is Bound"
else
  fail "Governance: PVC metrics-pvc phase is ${PVC_PHASE:-MISSING}"
fi

echo "----------------------------------------------"
echo "Summary: $PASS passed, $FAIL failed"

if [ "$SHOW_HINTS" = true ] && [ "$FAIL" -gt 0 ]; then
  echo ""
  echo "=== Progressive Hints ==="
  echo "- Chain 1 (checkout-api): Inspect Pending pod events on the worker node (taint/toleration), then inspect checkout-ingress pathType."
  echo "- Chain 2 (billing-api): Inspect CreateContainerConfigError ConfigMap name in templates/edge.yaml, then inspect livenessProbe port in values.yaml."
  echo "- Chain 3 (stream-api -> cache-store): Compare StatefulSet serviceName against the headless Service name, then inspect cache-store-netpol podSelector."
  echo "- Chain 4 (metrics-collector): Check metrics-pvc storageClassName (kubectl get sc), then inspect metrics-collector-rb subjects namespace."
fi

rm -f /tmp/sf48_checkout.out /tmp/sf48_billing.out /tmp/sf48_stream.out
[ "$FAIL" -eq 0 ]
