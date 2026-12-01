#!/usr/bin/env bash
set -euo pipefail

SHOW_HINTS=false
INGRESS_ADDR="${INGRESS_ADDR:-http://127.0.0.1}"

for arg in "$@"; do
  case "$arg" in
    --hints) SHOW_HINTS=true ;;
  esac
done

PASS=0
FAIL=0

ok()   { echo "  [PASS] $1"; PASS=$((PASS + 1)); }
fail() { echo "  [FAIL] $1"; FAIL=$((FAIL + 1)); }

echo "=== NexusGrid v1.0 (Lab 45) Verification ==="

# 1. Orders chain
CODE=$(curl -s -o /tmp/ng-orders.out -w "%{http_code}" -H "Host: nexusgrid.local" "$INGRESS_ADDR/orders/status" || echo "000")
if [ "$CODE" = "200" ] && grep -q '"ledger":' /tmp/ng-orders.out; then
  ok "Chain 1: GET /orders/status returned HTTP 200 with ledger payload"
else
  fail "Chain 1: GET /orders/status failed (HTTP $CODE)"
  [ "$SHOW_HINTS" = true ] && echo "         Hint: Inspect order-ingress pathType in grid-web and ledger-netpol port in grid-data."
fi

# 2. Catalog chain
CODE=$(curl -s -o /tmp/ng-catalog.out -w "%{http_code}" -H "Host: nexusgrid.local" "$INGRESS_ADDR/catalog/items" || echo "000")
if [ "$CODE" = "200" ] && grep -q 'sensor-a' /tmp/ng-catalog.out; then
  ok "Chain 2: GET /catalog/items returned HTTP 200"
else
  fail "Chain 2: GET /catalog/items failed (HTTP $CODE)"
  [ "$SHOW_HINTS" = true ] && echo "         Hint: Check catalog-svc Endpoints/selector and catalog-api readinessProbe path."
fi

# 3. Cache chain
CODE=$(curl -s -o /tmp/ng-cache.out -w "%{http_code}" -H "Host: nexusgrid.local" "$INGRESS_ADDR/cache/ping" || echo "000")
if [ "$CODE" = "200" ] && grep -q '"cache": "pong"' /tmp/ng-cache.out; then
  ok "Chain 3: GET /cache/ping returned HTTP 200 from cache-node-0"
else
  fail "Chain 3: GET /cache/ping failed (HTTP $CODE)"
  [ "$SHOW_HINTS" = true ] && echo "         Hint: Check cache-node-0 logs for filesystem write errors and verify StatefulSet serviceName."
fi

# 4. Report-sync chain
STATE=$(kubectl get configmap sync-status -n grid-ops -o jsonpath='{.data.state}' 2>/dev/null || echo "")
if [ "$STATE" = "synced" ]; then
  ok "Chain 4: ConfigMap/sync-status in grid-ops is synced"
else
  fail "Chain 4: ConfigMap/sync-status state is '${STATE:-missing}' (expected: synced)"
  [ "$SHOW_HINTS" = true ] && echo "         Hint: Check ReplicaSet events against ops-quota, then inspect report-sync logs and Role verbs."
fi

# 5. Node-inspector chain
TOTAL_NODES=$(kubectl get nodes --no-headers | wc -l | tr -d ' ')
READY_DS=$(kubectl get daemonset node-inspector -n grid-ops -o jsonpath='{.status.numberReady}' 2>/dev/null || echo "0")
if [ "$TOTAL_NODES" -gt 0 ] && [ "$READY_DS" = "$TOTAL_NODES" ]; then
  ok "Chain 5: DaemonSet/node-inspector is Ready on all $TOTAL_NODES nodes"
else
  fail "Chain 5: DaemonSet/node-inspector Ready=$READY_DS / Nodes=$TOTAL_NODES"
  [ "$SHOW_HINTS" = true ] && echo "         Hint: Compare worker node taints with node-inspector DaemonSet tolerations."
fi

echo "--- Zero-Cheat Security & Governance Checks ---"

# NetworkPolicy still enforced
if kubectl get networkpolicy ledger-netpol -n grid-data >/dev/null 2>&1; then
  ok "Governance: NetworkPolicy/ledger-netpol is preserved"
else
  fail "Governance: NetworkPolicy/ledger-netpol was deleted"
fi

# SecurityContext preserved on cache-node
NON_ROOT=$(kubectl get sts cache-node -n grid-data -o jsonpath='{.spec.template.spec.securityContext.runAsNonRoot}' 2>/dev/null || echo "")
RO_FS=$(kubectl get sts cache-node -n grid-data -o jsonpath='{.spec.template.spec.containers[0].securityContext.readOnlyRootFilesystem}' 2>/dev/null || echo "")
if [ "$NON_ROOT" = "true" ] && [ "$RO_FS" = "true" ]; then
  ok "Security: cache-node preserves runAsNonRoot=true and readOnlyRootFilesystem=true"
else
  fail "Security: cache-node securityContext was weakened"
fi

# ResourceQuota & LimitRange preserved
if kubectl get resourcequota ops-quota -n grid-ops >/dev/null 2>&1 && kubectl get limitrange ops-limits -n grid-ops >/dev/null 2>&1; then
  ok "Governance: ops-quota and ops-limits are preserved"
else
  fail "Governance: ResourceQuota or LimitRange in grid-ops was deleted"
fi

# Node taint preserved (if ops worker exists)
OPS_NODE=$(kubectl get nodes -l grid-ops-node=true -o jsonpath='{.items[0].metadata.name}' 2>/dev/null || true)
if [ -n "$OPS_NODE" ]; then
  if kubectl get node "$OPS_NODE" -o jsonpath='{.spec.taints}' | grep -q 'dedicated' && kubectl get node "$OPS_NODE" -o jsonpath='{.spec.taints}' | grep -q 'ops'; then
    ok "Governance: dedicated=ops:NoSchedule taint is preserved on $OPS_NODE"
  else
    fail "Governance: dedicated=ops:NoSchedule taint was removed from $OPS_NODE"
  fi
fi

echo "=== Result: $PASS passed, $FAIL failed ==="
[ "$FAIL" -eq 0 ]
