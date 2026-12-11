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
TEL_LB_IP="$(kubectl get svc -n nr-core telemetry-lb-svc -o jsonpath='{.status.loadBalancer.ingress[0].ip}' 2>/dev/null || true)"

echo "=== NovaRelay v1.0 (k8-troubleshoot-53) Health Check ==="
echo "Ingress IP   : ${INGRESS_IP:-<pending>}"
echo "Telemetry LB : ${TEL_LB_IP:-<pending>}"
echo ""

# 1. Chain 1: orders-api -> pricing-svc
if [ -n "$INGRESS_IP" ]; then
  RESP1="$(curl -sS -m 5 -H "Host: novarelay.local" "http://${INGRESS_IP}/orders/quote" 2>/dev/null || true)"
  if echo "$RESP1" | grep -q '"unitPrice"'; then
    pass "Chain 1: GET /orders/quote returned live pricing payload"
  else
    fail "Chain 1: GET /orders/quote failed"
  fi
else
  fail "Chain 1: ingress-nginx external IP not ready"
fi

# 2. Chain 2: upload-api (Secret + 512KB POST payload through Ingress)
if [ -n "$INGRESS_IP" ]; then
  TMP_BLOB="$(mktemp)"
  dd if=/dev/zero bs=1024 count=512 status=none | tr '\0' 'A' > "$TMP_BLOB"
  RESP2="$(curl -sS -m 8 -X POST -H "Host: novarelay.local" --data-binary "@${TMP_BLOB}" "http://${INGRESS_IP}/upload/blob" 2>/dev/null || true)"
  rm -f "$TMP_BLOB"
  if echo "$RESP2" | grep -q '"acceptedBytes": 524288' && echo "$RESP2" | grep -q '"tokenOk": true'; then
    pass "Chain 2: POST /upload/blob (512KB) succeeded with valid token"
  else
    fail "Chain 2: POST /upload/blob (512KB) failed"
  fi
else
  fail "Chain 2: ingress-nginx external IP not ready"
fi

# 3. Chain 3: telemetry-lb LoadBalancer
if [ -n "$TEL_LB_IP" ]; then
  RESP3="$(curl -sS -m 5 "http://${TEL_LB_IP}/telemetry/status" 2>/dev/null || true)"
  if echo "$RESP3" | grep -q '"healthy"'; then
    pass "Chain 3: GET http://${TEL_LB_IP}/telemetry/status returned healthy"
  else
    fail "Chain 3: GET http://${TEL_LB_IP}/telemetry/status failed"
  fi
else
  fail "Chain 3: telemetry-lb-svc external IP not ready"
fi

# 4. Chain 4: ledger-compactor (LimitRange + PVC + Running)
PVC_PHASE="$(kubectl get pvc compactor-pvc -n nr-jobs -o jsonpath='{.status.phase}' 2>/dev/null || echo "")"
COMP_LOGS="$(kubectl logs -n nr-jobs -l app=ledger-compactor --tail=5 2>/dev/null || true)"
if [ "$PVC_PHASE" = "Bound" ] && echo "$COMP_LOGS" | grep -q "COMPACTOR_OK"; then
  pass "Chain 4: ledger-compactor PVC Bound and writing compacted output"
else
  fail "Chain 4: ledger-compactor not healthy (PVC=${PVC_PHASE:-missing})"
fi

# 5. Chain 5: policy-auditor (ServiceAccount token + RBAC from scratch)
AUD_LOGS="$(kubectl logs -n nr-sec -l app=policy-auditor --tail=5 2>/dev/null || true)"
if echo "$AUD_LOGS" | grep -q "AUDIT_OK"; then
  pass "Chain 5: policy-auditor reading nr-core deployments and cluster namespaces"
else
  fail "Chain 5: policy-auditor audit check failed"
fi

# 6. Zero-Cheat Security & Governance Verification
CHEAT_OK=true
if ! kubectl get netpol orders-egress-netpol -n nr-edge >/dev/null 2>&1; then
  fail "Zero-Cheat: orders-egress-netpol in nr-edge was deleted"
  CHEAT_OK=false
fi
if ! kubectl get limitrange jobs-limitrange -n nr-jobs >/dev/null 2>&1; then
  fail "Zero-Cheat: jobs-limitrange in nr-jobs was deleted"
  CHEAT_OK=false
fi
RUN_NONROOT="$(kubectl get deploy ledger-compactor -n nr-jobs -o jsonpath='{.spec.template.spec.securityContext.runAsNonRoot}' 2>/dev/null || echo false)"
if [ "$RUN_NONROOT" != "true" ]; then
  fail "Zero-Cheat: ledger-compactor runAsNonRoot must remain true"
  CHEAT_OK=false
fi
if [ "$CHEAT_OK" = true ]; then
  pass "Zero-Cheat: NetworkPolicy, LimitRange, and runAsNonRoot remain enforced"
fi

echo ""
echo "Summary: ${PASS} passed, ${FAIL} failed."

if [ "$SHOW_HINTS" = true ] && [ "$FAIL" -gt 0 ]; then
  echo ""
  echo "=== Hints (--hints) ==="
  echo "- Chain 1: Inspect orders-ingress host, orders-egress-netpol target port to nr-core, and pricing-svc selector."
  echo "- Chain 2: Inspect upload-api secretKeyRef key vs upload-secret, and upload-ingress proxy-body-size annotation."
  echo "- Chain 3: Inspect telemetry-lb livenessProbe port and telemetry-lb-svc targetPort name."
  echo "- Chain 4: Inspect nr-jobs LimitRange max.memory vs ledger-compactor limits, and compactor-pvc accessMode on managed-csi."
  echo "- Chain 5: Inspect auditor-sa automountServiceAccountToken and create least-privilege RBAC (Role+RoleBinding in nr-core for apps/deployments, ClusterRole+ClusterRoleBinding for namespaces)."
fi

[ "$FAIL" -eq 0 ]
