#!/usr/bin/env bash
set -euo pipefail

SHOW_HINTS=false
if [[ "${1:-}" == "--hints" ]]; then
  SHOW_HINTS=true
fi

PASS=0
FAIL=0

pass() {
  echo "  [PASS] $1"
  PASS=$((PASS + 1))
}

fail() {
  echo "  [FAIL] $1"
  FAIL=$((FAIL + 1))
}

hint() {
  if [[ "$SHOW_HINTS" == "true" ]]; then
    echo "         Hint: $1"
  fi
}

INGRESS_IP="${INGRESS_IP:-$(kubectl get svc -n ingress-nginx ingress-nginx-controller -o jsonpath='{.status.loadBalancer.ingress[0].ip}' 2>/dev/null || true)}"
INGRESS_HOST="${HOST:-$(kubectl get ingress -n pulse-edge checkout-ingress -o jsonpath='{.spec.rules[0].host}' 2>/dev/null || echo 'pulse.local')}"

echo "============================================================"
echo "  StratoPulse v1.0 (Lab 44) — Verification"
echo "============================================================"
echo "  Target Host : ${INGRESS_HOST}"
echo "  Ingress IP  : ${INGRESS_IP:-<not-detected>}"
echo ""

# ------------------------------------------------------------
# Governance / Zero-Cheat Guardrails
# ------------------------------------------------------------
echo "--- Zero-Cheat Governance Checks ---"
if kubectl -n pulse-jobs get limitrange jobs-limits >/dev/null 2>&1; then
  LR_MAX=$(kubectl -n pulse-jobs get limitrange jobs-limits -o jsonpath='{.spec.limits[0].max.memory}' 2>/dev/null || true)
  if [[ -n "$LR_MAX" ]]; then
    pass "LimitRange/jobs-limits in pulse-jobs still enforces max memory (${LR_MAX})"
  else
    fail "LimitRange/jobs-limits max memory constraint was removed"
  fi
else
  fail "LimitRange/jobs-limits in pulse-jobs is missing"
fi

if kubectl -n pulse-core get networkpolicy default-deny-pulse-core >/dev/null 2>&1 \
  && kubectl -n pulse-core get networkpolicy pulse-core-ingress >/dev/null 2>&1; then
  pass "NetworkPolicies in pulse-core remain enforced"
else
  fail "Required NetworkPolicies (default-deny-pulse-core / pulse-core-ingress) were deleted"
fi

if kubectl -n pulse-jobs get role audit-writer-role >/dev/null 2>&1 \
  && kubectl -n pulse-jobs get rolebinding audit-writer-binding >/dev/null 2>&1; then
  pass "RBAC audit-writer-role & audit-writer-binding remain intact"
else
  fail "audit-writer-role / audit-writer-binding in pulse-jobs were deleted"
fi

TAINT_COUNT=$(kubectl get nodes -o jsonpath='{range .items[*]}{.spec.taints[?(@.key=="pulse-tier")].effect}{"\n"}{end}' 2>/dev/null | grep -c "NoExecute" || true)
if [[ "${TAINT_COUNT:-0}" -ge 1 ]]; then
  pass "Node taint pulse-tier=edge:NoExecute remains enforced"
else
  fail "Node taint pulse-tier=edge:NoExecute was removed"
fi

RO_FS=$(kubectl -n pulse-core get deploy session-store -o jsonpath='{.spec.template.spec.initContainers[0].securityContext.readOnlyRootFilesystem}' 2>/dev/null || echo "")
if [[ "$RO_FS" == "true" ]]; then
  pass "initContainer securityContext.readOnlyRootFilesystem=true remains enforced"
else
  fail "readOnlyRootFilesystem=true was disabled on session-store initContainer"
fi

# ------------------------------------------------------------
# Chain 1: checkout-web -> fraud-engine (/checkout/pay)
# ------------------------------------------------------------
echo ""
echo "--- Chain 1: Checkout & Fraud Engine (/checkout/pay) ---"
if [[ -n "$INGRESS_IP" ]]; then
  C_RESP=$(curl -sS -w "\n%{http_code}" --max-time 6 -H "Host: ${INGRESS_HOST}" "http://${INGRESS_IP}/checkout/pay" 2>/dev/null || echo -e "\n000")
  C_CODE=$(echo "$C_RESP" | tail -n1)
  C_BODY=$(echo "$C_RESP" | sed '$d')
  if [[ "$C_CODE" == "200" ]] && echo "$C_BODY" | grep -q '"payment": "authorized"'; then
    pass "GET /checkout/pay returned HTTP 200 with fraud approval"
  else
    fail "GET /checkout/pay returned HTTP ${C_CODE} (body: ${C_BODY:-empty})"
    hint "Inspect Ingress/checkout-ingress timeout annotations and verify Service/fraud-engine targetPort vs containerPort."
  fi
else
  fail "Cannot test /checkout/pay: Ingress IP not detected (export INGRESS_IP=...)"
fi

# ------------------------------------------------------------
# Chain 2: session-store -> session-api (/session/check)
# ------------------------------------------------------------
echo ""
echo "--- Chain 2: Session Store & Auth (/session/check) ---"
SS_READY=$(kubectl -n pulse-core get deploy session-store -o jsonpath='{.status.readyReplicas}' 2>/dev/null || echo "0")
if [[ "${SS_READY:-0}" -ge 1 ]]; then
  pass "Deployment/session-store in pulse-core is ${SS_READY}/1 Ready"
else
  fail "Deployment/session-store Ready=${SS_READY:-0}/1"
  hint "Inspect seed-session initContainer logs and volumeMounts for readOnlyRootFilesystem compatibility."
fi

if [[ -n "$INGRESS_IP" ]]; then
  S_RESP=$(curl -sS -w "\n%{http_code}" --max-time 4 -H "Host: ${INGRESS_HOST}" "http://${INGRESS_IP}/session/check" 2>/dev/null || echo -e "\n000")
  S_CODE=$(echo "$S_RESP" | tail -n1)
  S_BODY=$(echo "$S_RESP" | sed '$d')
  if [[ "$S_CODE" == "200" ]] && echo "$S_BODY" | grep -q '"session": "valid"'; then
    pass "GET /session/check succeeded with valid prod session key"
  else
    fail "GET /session/check returned HTTP ${S_CODE} (body: ${S_BODY:-empty})"
    hint "Compare Secret/session-secret api-key in pulse-edge with what session-store validates."
  fi
fi

# ------------------------------------------------------------
# Chain 3: audit-archiver Quota & RBAC (pulse-jobs)
# ------------------------------------------------------------
echo ""
echo "--- Chain 3: Audit Archiver Quota & RBAC ---"
AA_READY=$(kubectl -n pulse-jobs get deploy audit-archiver -o jsonpath='{.status.readyReplicas}' 2>/dev/null || echo "0")
AM_STATUS=$(kubectl -n pulse-jobs get configmap audit-marker -o jsonpath='{.data.status}' 2>/dev/null || echo "pending")
if [[ "${AA_READY:-0}" -ge 1 ]] && [[ "$AM_STATUS" == "archived" ]]; then
  pass "Deployment/audit-archiver is Ready and ConfigMap/audit-marker status='archived'"
else
  fail "audit-archiver Ready=${AA_READY:-0}/1, ConfigMap audit-marker status=${AM_STATUS}"
  hint "Check ReplicaSet events against jobs-limits LimitRange, then check audit-archiver logs & Role/audit-writer-role apiGroups."
fi

# ------------------------------------------------------------
# Chain 4: search-api Liveness & Ingress (/search/query/items)
# ------------------------------------------------------------
echo ""
echo "--- Chain 4: Search API Warmup & Ingress (/search/query/items) ---"
SA_READY=$(kubectl -n pulse-edge get deploy search-api -o jsonpath='{.status.readyReplicas}' 2>/dev/null || echo "0")
if [[ "${SA_READY:-0}" -ge 2 ]]; then
  pass "Deployment/search-api has ${SA_READY}/2 Ready replicas"
else
  fail "Deployment/search-api Ready=${SA_READY:-0}/2"
  hint "Check kubectl -n pulse-edge describe pod for livenessProbe timing vs container startup warmup."
fi

if [[ -n "$INGRESS_IP" ]]; then
  SR_RESP=$(curl -sS -w "\n%{http_code}" --max-time 4 -H "Host: ${INGRESS_HOST}" "http://${INGRESS_IP}/search/query/items" 2>/dev/null || echo -e "\n000")
  SR_CODE=$(echo "$SR_RESP" | tail -n1)
  SR_BODY=$(echo "$SR_RESP" | sed '$d')
  if [[ "$SR_CODE" == "200" ]] && echo "$SR_BODY" | grep -q '"item-1"'; then
    pass "GET /search/query/items returned HTTP 200"
  else
    fail "GET /search/query/items returned HTTP ${SR_CODE} (body: ${SR_BODY:-empty})"
    hint "Check Ingress/search-ingress pathType for /search/query vs subpaths."
  fi
fi

# ------------------------------------------------------------
# Chain 5: telemetry-agent DaemonSet & Cross-NS NetworkPolicy
# ------------------------------------------------------------
echo ""
echo "--- Chain 5: Telemetry DaemonSet & Collector NetworkPolicy ---"
DS_DESIRED=$(kubectl -n pulse-jobs get ds telemetry-agent -o jsonpath='{.status.desiredNumberScheduled}' 2>/dev/null || echo "0")
DS_READY=$(kubectl -n pulse-jobs get ds telemetry-agent -o jsonpath='{.status.numberReady}' 2>/dev/null || echo "0")
NODE_CNT=$(kubectl get nodes --no-headers 2>/dev/null | wc -l | tr -d ' ')
if [[ "${DS_DESIRED:-0}" -ge "${NODE_CNT:-1}" ]] && [[ "${DS_READY:-0}" -eq "${DS_DESIRED:-0}" ]] && [[ "${DS_READY:-0}" -ge 1 ]]; then
  pass "DaemonSet/telemetry-agent has ${DS_READY}/${DS_DESIRED} Ready pods across all ${NODE_CNT} nodes"
else
  fail "DaemonSet/telemetry-agent Ready=${DS_READY:-0}/${DS_DESIRED:-0} (cluster nodes=${NODE_CNT})"
  hint "Check DaemonSet toleration effect vs node taint (NoExecute), and compare telemetry-agent pod labels with NetworkPolicy/pulse-core-ingress."
fi

echo ""
echo "============================================================"
echo "  Summary: ${PASS} PASSED, ${FAIL} FAILED"
echo "============================================================"
if [[ "$FAIL" -gt 0 ]]; then
  echo "  Tip: Run './check.sh --hints' for directional clues."
  exit 1
fi
