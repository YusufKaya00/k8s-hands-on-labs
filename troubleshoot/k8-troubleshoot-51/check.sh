#!/usr/bin/env bash
set -euo pipefail

SHOW_HINTS=false
if [[ "${1:-}" == "--hints" ]]; then
  SHOW_HINTS=true
fi

PASS=0
FAIL=0

pass() { echo "[PASS] $1"; PASS=$((PASS + 1)); }
fail() {
  echo "[FAIL] $1"
  if [ "$SHOW_HINTS" = true ] && [ -n "${2:-}" ]; then
    echo "       Hint: $2"
  fi
  FAIL=$((FAIL + 1))
}

INGRESS_IP="$(kubectl get svc -n ingress-nginx ingress-nginx-controller -o jsonpath='{.status.loadBalancer.ingress[0].ip}' 2>/dev/null || true)"
ALERT_LB_IP="$(kubectl get svc -n pg-core alert-relay-lb -o jsonpath='{.status.loadBalancer.ingress[0].ip}' 2>/dev/null || true)"

echo "=== PulseGrid v1.0 Health Verification (k8-troubleshoot-51) ==="
echo "Ingress IP: ${INGRESS_IP:-<pending>} | Alert LB IP: ${ALERT_LB_IP:-<pending>}"
echo ""

# Chain 1: ingest-api via Direct Ingress
if [ -n "$INGRESS_IP" ] && curl -fsS --max-time 5 -H "Host: pulsegrid.local" "http://${INGRESS_IP}/ingest" | grep -q '"service": "ingest-api"'; then
  pass "Chain 1: ingest-api reachable via http://${INGRESS_IP}/ingest (Host: pulsegrid.local)"
else
  fail "Chain 1: ingest-api not reachable via Ingress (/ingest)" \
       "Check ingest-api readinessProbe path (/healthz vs /readyz) and ingest-ingress ingressClassName (nginx)."
fi

# Chain 2: gateway-api -> telemetry-svc via Direct Ingress + Cross-NS NetworkPolicy + DNS
if [ -n "$INGRESS_IP" ] && curl -fsS --max-time 5 -H "Host: pulsegrid.local" "http://${INGRESS_IP}/api/telemetry" | grep -q '"telemetry-svc"'; then
  pass "Chain 2: gateway-api -> telemetry-svc end-to-end flow healthy (/api/telemetry)"
else
  fail "Chain 2: gateway-api -> telemetry-svc flow failed (/api/telemetry)" \
       "Check gateway-ingress backend service port (80), gateway-egress-netpol DNS 53 UDP/TCP rule, and telemetry-svc Service port vs UPSTREAM_URL (8080)."
fi

# Chain 3: archive-writer PVC + ResourceQuota + runAsNonRoot
ARCHIVE_POD="$(kubectl get pods -n pg-data -l app=archive-writer -o jsonpath='{.items[0].metadata.name}' 2>/dev/null || true)"
if [ -n "$ARCHIVE_POD" ] && kubectl exec -n pg-data "$ARCHIVE_POD" -- grep -q 'archive-ok' /data/archive.log 2>/dev/null; then
  pass "Chain 3: archive-writer writing to /data/archive.log under ResourceQuota & non-root"
else
  fail "Chain 3: archive-writer not running or cannot write /data/archive.log" \
       "Add resources requests/limits for data-quota and set pod securityContext.fsGroup: 1000 while keeping runAsNonRoot: true."
fi

# Chain 4: alert-relay via Azure LoadBalancer
if [ -n "$ALERT_LB_IP" ] && curl -fsS --max-time 5 "http://${ALERT_LB_IP}/" | grep -q '"mode": "active"'; then
  pass "Chain 4: alert-relay reachable via LoadBalancer http://${ALERT_LB_IP}/"
else
  fail "Chain 4: alert-relay not reachable via alert-relay-lb" \
       "Fix alert-relay configMapRef name (alerts-config) and match alert-relay-lb selector (tier: core)."
fi

# Chain 5: cluster-auditor RBAC from scratch
AUDITOR_POD="$(kubectl get pods -n pg-audit -l app=cluster-auditor -o jsonpath='{.items[0].metadata.name}' 2>/dev/null || true)"
if [ -n "$AUDITOR_POD" ] && kubectl exec -n pg-audit "$AUDITOR_POD" -- python3 -c "import urllib.request; print(urllib.request.urlopen('http://127.0.0.1:8080/', timeout=3).read().decode())" 2>/dev/null | grep -q '"scope": "audit-ready"'; then
  pass "Chain 5: cluster-auditor RBAC verified (pg-core pods/services + cluster nodes)"
else
  fail "Chain 5: cluster-auditor API audit check failed (403 or unavailable)" \
       "Create a Role+RoleBinding in pg-core (get/list pods,services) and a ClusterRole+ClusterRoleBinding (get/list nodes) for system:serviceaccount:pg-audit:auditor-sa."
fi

echo ""
echo "=== Zero-Cheat Governance Checks ==="

# 1. NetworkPolicy preserved
if kubectl get networkpolicy -n pg-ingress gateway-egress-netpol >/dev/null 2>&1; then
  pass "Zero-Cheat: gateway-egress-netpol is still enforced in pg-ingress"
else
  fail "Zero-Cheat: gateway-egress-netpol was deleted" "Keep gateway-egress-netpol and add the required DNS egress rule."
fi

# 2. ResourceQuota preserved
if kubectl get resourcequota -n pg-data data-quota >/dev/null 2>&1; then
  pass "Zero-Cheat: data-quota ResourceQuota is still enforced in pg-data"
else
  fail "Zero-Cheat: data-quota ResourceQuota was deleted" "Keep data-quota and add requests/limits to archive-writer."
fi

# 3. runAsNonRoot preserved
RUN_AS_NON_ROOT="$(kubectl get deploy -n pg-data archive-writer -o jsonpath='{.spec.template.spec.securityContext.runAsNonRoot}' 2>/dev/null || true)"
if [ "$RUN_AS_NON_ROOT" = "true" ]; then
  pass "Zero-Cheat: archive-writer keeps runAsNonRoot: true"
else
  fail "Zero-Cheat: archive-writer runAsNonRoot was disabled" "Keep runAsNonRoot: true and configure fsGroup: 1000."
fi

# 4. Least-privilege RBAC (no cluster-admin / no cross-ns leak / no delete)
CAN_LIST_PG_DATA="$(kubectl auth can-i list pods -n pg-data --as=system:serviceaccount:pg-audit:auditor-sa 2>/dev/null || true)"
CAN_DELETE_PG_CORE="$(kubectl auth can-i delete pods -n pg-core --as=system:serviceaccount:pg-audit:auditor-sa 2>/dev/null || true)"
if [ "$CAN_LIST_PG_DATA" = "no" ] && [ "$CAN_DELETE_PG_CORE" = "no" ]; then
  pass "Zero-Cheat: auditor-sa follows least-privilege (no pg-data access, no delete verbs)"
else
  fail "Zero-Cheat: auditor-sa has overly broad permissions (pg-data list=$CAN_LIST_PG_DATA, pg-core delete=$CAN_DELETE_PG_CORE)" \
       "Do not grant cluster-admin or wildcard verbs; scope pods/services strictly to pg-core with get/list only."
fi

echo ""
echo "Summary: PASS=$PASS FAIL=$FAIL"
[ "$FAIL" -eq 0 ]
