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
STREAM_LB_IP="$(kubectl get svc -n og-core stream-lb-svc -o jsonpath='{.status.loadBalancer.ingress[0].ip}' 2>/dev/null || true)"

echo "=== OrionGate v1.0 (k8-troubleshoot-55) Health Check ==="
echo "Ingress IP : ${INGRESS_IP:-<pending>}"
echo "Stream LB  : ${STREAM_LB_IP:-<pending>}"
echo ""

# 1. Chain 1: checkout-api -> pricing-alias -> pricing-svc
if [ -n "$INGRESS_IP" ]; then
  RESP1="$(curl -sS -m 5 -H "Host: oriongate.local" "http://${INGRESS_IP}/checkout/quote" 2>/dev/null || true)"
  if echo "$RESP1" | grep -q '"service": "checkout-api"' && echo "$RESP1" | grep -q '"totalCents": 4950'; then
    pass "Chain 1: GET /checkout/quote returned live pricing quote"
  else
    fail "Chain 1: GET /checkout/quote failed"
  fi
else
  fail "Chain 1: ingress-nginx external IP not ready"
fi

# 2. Chain 2: webhook-api (/webhook/status)
if [ -n "$INGRESS_IP" ]; then
  RESP2="$(curl -sS -m 5 -H "Host: hooks.oriongate.local" "http://${INGRESS_IP}/webhook/status" 2>/dev/null || true)"
  if echo "$RESP2" | grep -q '"ruleset": "loaded"' && echo "$RESP2" | grep -q '"status": "active"'; then
    pass "Chain 2: GET /webhook/status returned active webhook ruleset"
  else
    fail "Chain 2: GET /webhook/status failed"
  fi
else
  fail "Chain 2: ingress-nginx external IP not ready"
fi

# 3. Chain 3: stream-lb Azure LoadBalancer
if [ -n "$STREAM_LB_IP" ]; then
  RESP3="$(curl -sS -m 5 "http://${STREAM_LB_IP}/stream/health" 2>/dev/null || true)"
  if echo "$RESP3" | grep -q '"service": "stream-lb"' && echo "$RESP3" | grep -q '"status": "streaming"'; then
    pass "Chain 3: GET http://${STREAM_LB_IP}/stream/health returned streaming status"
  else
    fail "Chain 3: GET http://${STREAM_LB_IP}/stream/health failed"
  fi
else
  fail "Chain 3: stream-lb-svc external IP not ready"
fi

# 4. Chain 4: ledger-sync
PVC_PHASE="$(kubectl get pvc ledger-pvc -n og-jobs -o jsonpath='{.status.phase}' 2>/dev/null || echo "")"
LEDGER_LOGS="$(kubectl logs -n og-jobs -l app=ledger-sync --tail=5 2>/dev/null || true)"
if [ "$PVC_PHASE" = "Bound" ] && echo "$LEDGER_LOGS" | grep -q "LEDGER_SYNC_OK"; then
  pass "Chain 4: ledger-sync PVC Bound and compacting ledger cleanly"
else
  fail "Chain 4: ledger-sync not healthy (PVC=${PVC_PHASE:-missing})"
fi

# 5. Chain 5: compliance-watcher
WATCH_LOGS="$(kubectl logs -n og-ops -l app=compliance-watcher --tail=5 2>/dev/null || true)"
if echo "$WATCH_LOGS" | grep -q "WATCHER_OK"; then
  pass "Chain 5: compliance-watcher reading og-edge ingresses/deployments and cluster ingressclasses"
else
  fail "Chain 5: compliance-watcher check failed"
fi

# 6. Zero-Cheat Security & Governance Verification
CHEAT_OK=true
if ! kubectl get netpol pricing-ingress-netpol -n og-core >/dev/null 2>&1; then
  fail "Zero-Cheat: pricing-ingress-netpol in og-core was deleted"
  CHEAT_OK=false
else
  NETPOL_FROM="$(kubectl get netpol pricing-ingress-netpol -n og-core -o jsonpath='{.spec.ingress[0].from}' 2>/dev/null || true)"
  if [ -z "$NETPOL_FROM" ]; then
    fail "Zero-Cheat: pricing-ingress-netpol in og-core must keep restricted ingress.from selectors"
    CHEAT_OK=false
  fi
fi
if ! kubectl get limitrange jobs-limitrange -n og-jobs >/dev/null 2>&1; then
  fail "Zero-Cheat: jobs-limitrange in og-jobs was deleted"
  CHEAT_OK=false
fi
if ! kubectl get resourcequota ops-quota -n og-ops >/dev/null 2>&1; then
  fail "Zero-Cheat: ops-quota in og-ops was deleted"
  CHEAT_OK=false
fi
CONT_NONROOT="$(kubectl get deploy ledger-sync -n og-jobs -o jsonpath='{.spec.template.spec.containers[0].securityContext.runAsNonRoot}' 2>/dev/null || echo "")"
POD_NONROOT="$(kubectl get deploy ledger-sync -n og-jobs -o jsonpath='{.spec.template.spec.securityContext.runAsNonRoot}' 2>/dev/null || echo "")"
if ! { [ "$CONT_NONROOT" = "true" ] || { [ "$POD_NONROOT" = "true" ] && [ "$CONT_NONROOT" != "false" ]; }; }; then
  fail "Zero-Cheat: ledger-sync runAsNonRoot must remain true"
  CHEAT_OK=false
fi
CAN_DELETE_SECRETS="$(kubectl auth can-i delete secrets --all-namespaces --as=system:serviceaccount:og-ops:watcher-sa 2>/dev/null || true)"
if [ "$CAN_DELETE_SECRETS" = "yes" ]; then
  fail "Zero-Cheat: watcher-sa has overly broad cluster privileges (use least-privilege RBAC)"
  CHEAT_OK=false
fi
if [ "$CHEAT_OK" = true ]; then
  pass "Zero-Cheat: NetworkPolicy, LimitRange, ResourceQuota, runAsNonRoot, and least-privilege RBAC remain enforced"
fi

echo ""
echo "Summary: ${PASS} passed, ${FAIL} failed."

if [ "$SHOW_HINTS" = true ] && [ "$FAIL" -gt 0 ]; then
  echo ""
  echo "=== Hints (--hints) ==="
  echo "- Chain 1: Inspect checkout-ingress pathType (Prefix vs Exact), pricing-alias ExternalName target namespace (og-core), and pricing-ingress-netpol combined namespaceSelector + podSelector (app: checkout-api)."
  echo "- Chain 2: Inspect webhook-ingress SSL redirect annotation (force-ssl-redirect) and webhook-api livenessProbe/startupProbe warmup budget (12s ruleset load)."
  echo "- Chain 3: Inspect stream-lb-svc loadBalancerSourceRanges (AKS NSG) and stream-lb BIND_HOST (0.0.0.0 vs 127.0.0.1)."
  echo "- Chain 4: Inspect ledger-sync runAsUser vs runAsNonRoot (keep runAsNonRoot: true), Pod securityContext fsGroup for Azure Disk PVC write permissions, and container memory limit vs 48MiB compaction buffer (within jobs-limitrange)."
  echo "- Chain 5: Inspect compliance-watcher emptyDir volume mountPath vs prepare-targets initContainer (/work), and create least-privilege RBAC for watcher-sa (Role+RoleBinding in og-edge for networking.k8s.io/ingresses & apps/deployments, ClusterRole+ClusterRoleBinding for networking.k8s.io/ingressclasses)."
fi

[ "$FAIL" -eq 0 ]
