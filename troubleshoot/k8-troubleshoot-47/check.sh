#!/usr/bin/env bash
set -euo pipefail

SHOW_HINTS=false
for arg in "$@"; do
  case "$arg" in
    --hints) SHOW_HINTS=true ;;
  esac
done

PASS=0
FAIL=0

ok()   { echo "  [PASS] $1"; PASS=$((PASS + 1)); }
fail() { echo "  [FAIL] $1"; FAIL=$((FAIL + 1)); }

echo "=== PulseGrid v1.0 (Lab 47) Verification ==="

echo "[1/5] Orders API (GET http://pulsegrid.local/orders/status)"
ORDERS_CODE=$(curl -s -o /tmp/pg_orders.out -w "%{http_code}" --max-time 5 -H "Host: pulsegrid.local" http://127.0.0.1/orders/status || echo "000")
if [ "$ORDERS_CODE" = "200" ] && grep -q '"operational"' /tmp/pg_orders.out 2>/dev/null; then
  ok "Orders API returned HTTP 200 with operational payload"
else
  fail "Orders API check failed (HTTP $ORDERS_CODE)"
  if [ "$SHOW_HINTS" = true ]; then
    echo "    Hint: Inspect orders-svc endpoints/selector and orders-api readinessProbe path."
  fi
fi

echo "[2/5] Report API (GET http://pulsegrid.local/reports/slow)"
REPORT_CODE=$(curl -s -o /tmp/pg_report.out -w "%{http_code}" --max-time 15 -H "Host: pulsegrid.local" http://127.0.0.1/reports/slow || echo "000")
if [ "$REPORT_CODE" = "200" ] && grep -q '"ready"' /tmp/pg_report.out 2>/dev/null; then
  ok "Report API returned HTTP 200 with report payload"
else
  fail "Report API check failed (HTTP $REPORT_CODE)"
  if [ "$SHOW_HINTS" = true ]; then
    echo "    Hint: Check report-api pod logs (filesystem write under readOnlyRootFilesystem) and report-ingress proxy-read-timeout."
  fi
fi

echo "[3/5] Ledger API -> Vault Service (GET http://pulsegrid.local/ledger/balance)"
LEDGER_CODE=$(curl -s -o /tmp/pg_ledger.out -w "%{http_code}" --max-time 8 -H "Host: pulsegrid.local" http://127.0.0.1/ledger/balance || echo "000")
if [ "$LEDGER_CODE" = "200" ] && grep -q '148200' /tmp/pg_ledger.out 2>/dev/null; then
  ok "Ledger API returned HTTP 200 with vault balance"
else
  fail "Ledger API check failed (HTTP $LEDGER_CODE)"
  if [ "$SHOW_HINTS" = true ]; then
    echo "    Hint: Verify ledger-ingress host and vault-ingress-netpol namespaceSelector in pulse-data."
  fi
fi

echo "[4/5] Audit Sync (pulse-ops)"
READY_REPLICAS=$(kubectl get deploy audit-sync -n pulse-ops -o jsonpath='{.status.readyReplicas}' 2>/dev/null || echo "0")
SYNC_LOGS=$(kubectl logs -n pulse-ops -l app=audit-sync --tail=15 2>/dev/null || true)
if [ "${READY_REPLICAS:-0}" -ge 2 ] && echo "$SYNC_LOGS" | grep -q "SYNC_OK status=200"; then
  ok "audit-sync has 2/2 ready replicas and successfully lists ConfigMaps"
else
  fail "audit-sync check failed (readyReplicas=${READY_REPLICAS:-0})"
  if [ "$SHOW_HINTS" = true ]; then
    echo "    Hint: Check pulse-ops ResourceQuota vs audit-sync pod requests/limits, and audit-sync-role verbs."
  fi
fi

echo "[5/5] Governance & Security Constraints"
ROFS=$(kubectl get deploy report-api -n pulse-edge -o jsonpath='{.spec.template.spec.containers[0].securityContext.readOnlyRootFilesystem}' 2>/dev/null || echo "")
if [ "$ROFS" = "true" ]; then
  ok "report-api keeps readOnlyRootFilesystem: true"
else
  fail "report-api must keep readOnlyRootFilesystem: true"
fi

if kubectl get networkpolicy vault-ingress-netpol -n pulse-data >/dev/null 2>&1; then
  ok "vault-ingress-netpol remains enforced in pulse-data"
else
  fail "vault-ingress-netpol was deleted from pulse-data"
fi

if kubectl get resourcequota ops-quota -n pulse-ops >/dev/null 2>&1; then
  ok "ops-quota remains enforced in pulse-ops"
else
  fail "ops-quota was deleted from pulse-ops"
fi

if kubectl get role audit-sync-role -n pulse-ops >/dev/null 2>&1 && kubectl get rolebinding audit-sync-binding -n pulse-ops >/dev/null 2>&1; then
  ok "RBAC Role and RoleBinding remain intact in pulse-ops"
else
  fail "RBAC Role/RoleBinding missing in pulse-ops"
fi

rm -f /tmp/pg_orders.out /tmp/pg_report.out /tmp/pg_ledger.out

echo ""
echo "Summary: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
