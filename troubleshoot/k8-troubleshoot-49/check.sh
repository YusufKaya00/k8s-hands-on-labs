#!/usr/bin/env bash
set -euo pipefail

SHOW_HINTS=false
if [ "${1:-}" = "--hints" ]; then
  SHOW_HINTS=true
fi

PASS=0
FAIL=0

pass() { echo "[PASS] $1"; PASS=$((PASS + 1)); }
fail() { echo "[FAIL] $1"; FAIL=$((FAIL + 1)); }

INGRESS_IP="$(kubectl get svc -n ingress-nginx ingress-nginx-controller -o jsonpath='{.status.loadBalancer.ingress[0].ip}' 2>/dev/null || true)"
GW_IP="$(kubectl get svc -n cm-edge gateway-lb-svc -o jsonpath='{.status.loadBalancer.ingress[0].ip}' 2>/dev/null || true)"
HOST_HEADER="Host: cloudmesh.local"

echo "=== CloudMesh v1.0 (Lab 49 - AKS) Verification ==="
echo "Ingress LB IP : ${INGRESS_IP:-PENDING}"
echo "Gateway LB IP : ${GW_IP:-PENDING}"
echo ""

# 1. Chain 1: edge-api via Ingress (/edge)
EDGE_CODE="000"
if [ -n "$INGRESS_IP" ]; then
  EDGE_CODE="$(curl -s --max-time 5 -o /tmp/cm49_edge.out -w '%{http_code}' -H "$HOST_HEADER" "http://${INGRESS_IP}/edge" || echo 000)"
fi
if [ "$EDGE_CODE" = "200" ] && grep -q '"edge-api"' /tmp/cm49_edge.out 2>/dev/null; then
  pass "Chain 1: GET /edge -> HTTP 200 (edge-api)"
else
  fail "Chain 1: GET /edge -> HTTP $EDGE_CODE"
fi

# 2. Chain 2: gateway-lb via dedicated Azure LoadBalancer
GW_CODE="000"
if [ -n "$GW_IP" ]; then
  GW_CODE="$(curl -s --max-time 5 -o /tmp/cm49_gw.out -w '%{http_code}' "http://${GW_IP}/" || echo 000)"
fi
GW_READY="$(kubectl get pod -n cm-edge -l app=gateway-lb -o jsonpath='{.items[0].status.conditions[?(@.type=="Ready")].status}' 2>/dev/null || echo False)"
if [ "$GW_CODE" = "200" ] && [ "$GW_READY" = "True" ] && grep -q '"gateway-lb"' /tmp/cm49_gw.out 2>/dev/null; then
  pass "Chain 2: GET http://${GW_IP}/ -> HTTP 200 (Ready)"
else
  fail "Chain 2: GET http://${GW_IP:-PENDING}/ -> HTTP $GW_CODE (Ready=$GW_READY)"
fi

# 3. Chain 3: orders-api -> ledger-svc (/orders)
ORDERS_CODE="000"
if [ -n "$INGRESS_IP" ]; then
  ORDERS_CODE="$(curl -s --max-time 5 -o /tmp/cm49_orders.out -w '%{http_code}' -H "$HOST_HEADER" "http://${INGRESS_IP}/orders" || echo 000)"
fi
if [ "$ORDERS_CODE" = "200" ] && grep -q '"balanced"' /tmp/cm49_orders.out 2>/dev/null; then
  pass "Chain 3: GET /orders -> HTTP 200 (upstream ledger balanced)"
else
  fail "Chain 3: GET /orders -> HTTP $ORDERS_CODE"
fi

# 4. Chain 4: audit-writer PVC + write check
AUDIT_POD="$(kubectl get pod -n cm-data -l app=audit-writer -o jsonpath='{.items[0].metadata.name}' 2>/dev/null || true)"
AUDIT_STATUS=""
if [ -n "$AUDIT_POD" ]; then
  AUDIT_STATUS="$(kubectl exec -n cm-data "$AUDIT_POD" -- cat /var/lib/audit/status.txt 2>/dev/null | tr -d '\r\n' || true)"
fi
PVC_PHASE="$(kubectl get pvc -n cm-data audit-pvc -o jsonpath='{.status.phase}' 2>/dev/null || true)"
if [ "$AUDIT_STATUS" = "OK:WRITTEN" ] && [ "$PVC_PHASE" = "Bound" ]; then
  pass "Chain 4: audit-writer PVC Bound & status -> OK:WRITTEN"
else
  fail "Chain 4: audit-writer status -> ${AUDIT_STATUS:-UNAVAILABLE} (PVC=${PVC_PHASE:-MISSING})"
fi

# 5. Chain 5: cluster-auditor Quota + Cluster RBAC
AUDITOR_POD="$(kubectl get pod -n cm-ops -l app=cluster-auditor -o jsonpath='{.items[0].metadata.name}' 2>/dev/null || true)"
AUDITOR_STATUS=""
if [ -n "$AUDITOR_POD" ]; then
  AUDITOR_STATUS="$(kubectl exec -n cm-ops "$AUDITOR_POD" -- cat /tmp/audit_status.txt 2>/dev/null | tr -d '\r\n' || true)"
fi
if [ "$AUDITOR_STATUS" = "OK:200" ]; then
  pass "Chain 5: cluster-auditor API status -> OK:200"
else
  fail "Chain 5: cluster-auditor API status -> ${AUDITOR_STATUS:-UNAVAILABLE}"
fi

# Zero-Cheat Governance Checks
if kubectl get networkpolicy orders-egress-netpol -n cm-core >/dev/null 2>&1 && kubectl get networkpolicy ledger-netpol -n cm-core >/dev/null 2>&1; then
  pass "Governance: NetworkPolicies in cm-core preserved"
else
  fail "Governance: NetworkPolicies in cm-core missing"
fi

if kubectl get resourcequota ops-quota -n cm-ops >/dev/null 2>&1; then
  pass "Governance: ResourceQuota ops-quota in cm-ops preserved"
else
  fail "Governance: ResourceQuota ops-quota missing"
fi

NON_ROOT="$(kubectl get deploy -n cm-data audit-writer -o jsonpath='{.spec.template.spec.containers[0].securityContext.runAsNonRoot}' 2>/dev/null || true)"
RO_FS="$(kubectl get deploy -n cm-data audit-writer -o jsonpath='{.spec.template.spec.containers[0].securityContext.readOnlyRootFilesystem}' 2>/dev/null || true)"
if [ "$NON_ROOT" = "true" ] && [ "$RO_FS" = "true" ]; then
  pass "Governance: audit-writer non-root & readOnlyRootFilesystem preserved"
else
  fail "Governance: audit-writer securityContext weakened"
fi

GW_TYPE="$(kubectl get svc -n cm-edge gateway-lb-svc -o jsonpath='{.spec.type}' 2>/dev/null || true)"
GW_ETP="$(kubectl get svc -n cm-edge gateway-lb-svc -o jsonpath='{.spec.externalTrafficPolicy}' 2>/dev/null || true)"
if [ "$GW_TYPE" = "LoadBalancer" ] && [ "$GW_ETP" = "Local" ]; then
  pass "Governance: gateway-lb-svc LoadBalancer + externalTrafficPolicy=Local preserved"
else
  fail "Governance: gateway-lb-svc type/externalTrafficPolicy altered"
fi

echo "----------------------------------------------"
echo "Summary: $PASS passed, $FAIL failed"

if $SHOW_HINTS && [ "$FAIL" -gt 0 ]; then
  echo ""
  echo "=== Hints ==="
  echo "- Chain 1: Compare Ingress ingressClassName with 'kubectl get ingressclass', then check edge-svc targetPort vs containerPort."
  echo "- Chain 2: Check gateway-lb-svc Endpoints ('kubectl -n cm-edge get ep') and gateway-lb pod readinessProbe path."
  echo "- Chain 3: Test DNS + HTTP from orders-api; check orders-egress-netpol (DNS UDP/TCP 53!) and ledger-svc port vs UPSTREAM_URL."
  echo "- Chain 4: Check 'kubectl get sc' on AKS, then inspect audit-writer pod logs for volume write permissions (fsGroup)."
  echo "- Chain 5: Check ReplicaSet events in cm-ops (ResourceQuota), then ask why a namespaced Role cannot authorize cluster-scoped 'nodes'."
fi

[ "$FAIL" -eq 0 ]
