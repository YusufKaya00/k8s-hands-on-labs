#!/usr/bin/env bash
set -euo pipefail

SHOW_HINTS=false
if [[ "${1:-}" == "--hints" ]]; then
  SHOW_HINTS=true
fi

PASS=0
FAIL=0

pass() { echo "[PASS] $1"; PASS=$((PASS + 1)); }
fail() { echo "[FAIL] $1"; FAIL=$((FAIL + 1)); }

INGRESS_IP="$(kubectl get svc -n ingress-nginx ingress-nginx-controller -o jsonpath='{.status.loadBalancer.ingress[0].ip}' 2>/dev/null || true)"
EDGE_LB_IP="$(kubectl get svc -n vm-edge edge-lb-svc -o jsonpath='{.status.loadBalancer.ingress[0].ip}' 2>/dev/null || true)"

echo "=== VectorMesh v1.0 (k8-troubleshoot-52) Health Check ==="
echo "Ingress IP : ${INGRESS_IP:-<pending>}"
echo "Edge LB IP : ${EDGE_LB_IP:-<pending>}"
echo ""

# 1. Chain 1: catalog-api -> inventory-alias -> inventory-svc
if [ -n "$INGRESS_IP" ]; then
  RESP1="$(curl -sS -m 5 -H "Host: vectormesh.local" "http://${INGRESS_IP}/catalog/items" 2>/dev/null || true)"
  if echo "$RESP1" | grep -q '"router-x1"'; then
    pass "Chain 1: GET /catalog/items returned inventory payload"
  else
    fail "Chain 1: GET /catalog/items failed"
  fi
else
  fail "Chain 1: ingress-nginx external IP not ready"
fi

# 2. Chain 2: query-api -> shard-0.shard-headless
if [ -n "$INGRESS_IP" ]; then
  RESP2="$(curl -sS -m 5 -H "Host: vectormesh.local" "http://${INGRESS_IP}/query/state" 2>/dev/null || true)"
  if echo "$RESP2" | grep -q '"shard-0"' && echo "$RESP2" | grep -q '"synced"'; then
    pass "Chain 2: GET /query/state returned synced shard-0 state"
  else
    fail "Chain 2: GET /query/state failed"
  fi
else
  fail "Chain 2: ingress-nginx external IP not ready"
fi

# 3. Chain 3: edge-lb LoadBalancer
if [ -n "$EDGE_LB_IP" ]; then
  RESP3="$(curl -sS -m 5 "http://${EDGE_LB_IP}/edge/ping" 2>/dev/null || true)"
  if echo "$RESP3" | grep -q '"pong"'; then
    pass "Chain 3: GET http://${EDGE_LB_IP}/edge/ping returned pong"
  else
    fail "Chain 3: GET http://${EDGE_LB_IP}/edge/ping failed"
  fi
else
  fail "Chain 3: edge-lb-svc external IP not ready"
fi

# 4. Chain 4: node-inspector DaemonSet
NODE_COUNT="$(kubectl get nodes --no-headers 2>/dev/null | wc -l | tr -d ' ')"
DS_READY="$(kubectl get ds node-inspector -n vm-ops -o jsonpath='{.status.numberReady}' 2>/dev/null || echo 0)"
DS_DESIRED="$(kubectl get ds node-inspector -n vm-ops -o jsonpath='{.status.desiredNumberScheduled}' 2>/dev/null || echo 0)"
if [ "${NODE_COUNT:-0}" -gt 0 ] && [ "${DS_READY:-0}" -eq "${NODE_COUNT}" ] && [ "${DS_DESIRED:-0}" -eq "${NODE_COUNT}" ]; then
  pass "Chain 4: node-inspector DaemonSet ready on all ${NODE_COUNT} nodes"
else
  fail "Chain 4: node-inspector DaemonSet not ready on all nodes (${DS_READY:-0}/${NODE_COUNT:-0})"
fi

# 5. Chain 5: mesh-snapshotter CronJob + RBAC
SUSPENDED="$(kubectl get cronjob mesh-snapshotter -n vm-ops -o jsonpath='{.spec.suspend}' 2>/dev/null || echo true)"
LAST_JOB="$(kubectl get jobs -n vm-ops -l app=mesh-snapshotter --sort-by=.metadata.creationTimestamp -o jsonpath='{.items[-1].metadata.name}' 2>/dev/null || true)"
if [ -z "$LAST_JOB" ]; then
  LAST_JOB="$(kubectl get jobs -n vm-ops --sort-by=.metadata.creationTimestamp -o jsonpath='{.items[-1].metadata.name}' 2>/dev/null || true)"
fi
JOB_SUCCEEDED="0"
if [ -n "$LAST_JOB" ]; then
  JOB_SUCCEEDED="$(kubectl get job "$LAST_JOB" -n vm-ops -o jsonpath='{.status.succeeded}' 2>/dev/null || echo 0)"
fi
if [ "$SUSPENDED" = "false" ] && [ "${JOB_SUCCEEDED:-0}" -ge 1 ]; then
  pass "Chain 5: mesh-snapshotter CronJob active and latest Job (${LAST_JOB}) succeeded"
else
  fail "Chain 5: mesh-snapshotter CronJob not active or has no succeeded Job"
fi

# 6. Zero-Cheat Security & Governance Verification
CHEAT_OK=true
if ! kubectl get netpol inventory-ingress-netpol -n vm-mesh >/dev/null 2>&1; then
  fail "Zero-Cheat: inventory-ingress-netpol in vm-mesh was deleted"
  CHEAT_OK=false
fi
if ! kubectl get netpol query-egress-netpol -n vm-edge >/dev/null 2>&1; then
  fail "Zero-Cheat: query-egress-netpol in vm-edge was deleted"
  CHEAT_OK=false
fi
RO_ROOT="$(kubectl get ds node-inspector -n vm-ops -o jsonpath='{.spec.template.spec.containers[0].securityContext.readOnlyRootFilesystem}' 2>/dev/null || echo false)"
if [ "$RO_ROOT" != "true" ]; then
  fail "Zero-Cheat: node-inspector readOnlyRootFilesystem must remain true"
  CHEAT_OK=false
fi
EXT_POLICY="$(kubectl get svc edge-lb-svc -n vm-edge -o jsonpath='{.spec.externalTrafficPolicy}' 2>/dev/null || echo "")"
if [ "$EXT_POLICY" != "Local" ]; then
  fail "Zero-Cheat: edge-lb-svc externalTrafficPolicy must remain Local"
  CHEAT_OK=false
fi
if [ "$CHEAT_OK" = true ]; then
  pass "Zero-Cheat: NetworkPolicies, readOnlyRootFilesystem, and externalTrafficPolicy=Local enforced"
fi

echo ""
echo "Summary: ${PASS} passed, ${FAIL} failed."

if [ "$SHOW_HINTS" = true ] && [ "$FAIL" -gt 0 ]; then
  echo ""
  echo "=== Hints (--hints) ==="
  echo "- Chain 1: Inspect catalog-ingress pathType, inventory-alias ExternalName FQDN, and inventory-ingress-netpol namespaceSelector."
  echo "- Chain 2: Inspect shard StatefulSet serviceName, query-egress-netpol DNS egress (port 53), and query-api initContainer URL."
  echo "- Chain 3: Inspect edge-lb-svc targetPort and edge-lb readinessProbe path."
  echo "- Chain 4: Inspect node-inspector DaemonSet nodeSelector and /tmp volume mount under readOnlyRootFilesystem: true."
  echo "- Chain 5: Inspect mesh-snapshotter CronJob suspend flag and create RBAC for snapshotter-sa (Role+RoleBinding in vm-mesh for pods/services, ClusterRole+ClusterRoleBinding for nodes)."
fi

[ "$FAIL" -eq 0 ]
