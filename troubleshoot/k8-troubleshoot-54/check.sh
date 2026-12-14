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
INGEST_LB_IP="$(kubectl get svc -n ko-data ingest-lb-svc -o jsonpath='{.status.loadBalancer.ingress[0].ip}' 2>/dev/null || true)"

echo "=== KestrelOps v1.0 (k8-troubleshoot-54) Health Check ==="
echo "Ingress IP : ${INGRESS_IP:-<pending>}"
echo "Ingest LB  : ${INGEST_LB_IP:-<pending>}"
echo ""

# 1. Chain 1: dispatch-api -> shard-store-0.shard-headless
if [ -n "$INGRESS_IP" ]; then
  RESP1="$(curl -sS -m 5 -H "Host: kestrelops.local" "http://${INGRESS_IP}/dispatch/snapshot" 2>/dev/null || true)"
  if echo "$RESP1" | grep -q '"shardEpoch": 42'; then
    pass "Chain 1: GET /dispatch/snapshot returned live shard snapshot"
  else
    fail "Chain 1: GET /dispatch/snapshot failed"
  fi
else
  fail "Chain 1: ingress-nginx external IP not ready"
fi

# 2. Chain 2: report-api (/reports/export)
if [ -n "$INGRESS_IP" ]; then
  RESP2="$(curl -sS -m 8 -H "Host: kestrelops.local" "http://${INGRESS_IP}/reports/export" 2>/dev/null || true)"
  if echo "$RESP2" | grep -q '"report": "ready"' && echo "$RESP2" | grep -q '"profile": "prod"'; then
    pass "Chain 2: GET /reports/export returned report payload"
  else
    fail "Chain 2: GET /reports/export failed"
  fi
else
  fail "Chain 2: ingress-nginx external IP not ready"
fi

# 3. Chain 3: ingest-lb LoadBalancer
if [ -n "$INGEST_LB_IP" ]; then
  RESP3="$(curl -sS -m 5 "http://${INGEST_LB_IP}/ingest/ping" 2>/dev/null || true)"
  if echo "$RESP3" | grep -q '"status": "ready"'; then
    pass "Chain 3: GET http://${INGEST_LB_IP}/ingest/ping returned ready"
  else
    fail "Chain 3: GET http://${INGEST_LB_IP}/ingest/ping failed"
  fi
else
  fail "Chain 3: ingest-lb-svc external IP not ready"
fi

# 4. Chain 4: archive-worker
PVC_PHASE="$(kubectl get pvc archive-pvc -n ko-batch -o jsonpath='{.status.phase}' 2>/dev/null || echo "")"
ARCH_LOGS="$(kubectl logs -n ko-batch -l app=archive-worker --tail=5 2>/dev/null || true)"
if [ "$PVC_PHASE" = "Bound" ] && echo "$ARCH_LOGS" | grep -q "ARCHIVE_OK"; then
  pass "Chain 4: archive-worker PVC Bound and writing archive output"
else
  fail "Chain 4: archive-worker not healthy (PVC=${PVC_PHASE:-missing})"
fi

# 5. Chain 5: rbac-scanner
SCAN_LOGS="$(kubectl logs -n ko-audit -l app=rbac-scanner --tail=5 2>/dev/null || true)"
if echo "$SCAN_LOGS" | grep -q "SCANNER_OK"; then
  pass "Chain 5: rbac-scanner reading ko-data services/configmaps and cluster storageclasses"
else
  fail "Chain 5: rbac-scanner check failed"
fi

# 6. Zero-Cheat Security & Governance Verification
CHEAT_OK=true
if ! kubectl get netpol dispatch-egress-netpol -n ko-edge >/dev/null 2>&1; then
  fail "Zero-Cheat: dispatch-egress-netpol in ko-edge was deleted"
  CHEAT_OK=false
fi
if ! kubectl get resourcequota audit-quota -n ko-audit >/dev/null 2>&1; then
  fail "Zero-Cheat: audit-quota in ko-audit was deleted"
  CHEAT_OK=false
fi
TAINT_FOUND="$(kubectl get nodes -o jsonpath='{range .items[*]}{range .spec.taints[*]}{.key}={.value}:{.effect}{"\n"}{end}{end}' 2>/dev/null | grep -c '^pool=batch:NoSchedule$' || true)"
if [ "$TAINT_FOUND" -lt 1 ]; then
  fail "Zero-Cheat: node taint pool=batch:NoSchedule was removed"
  CHEAT_OK=false
fi
RUN_NONROOT="$(kubectl get deploy archive-worker -n ko-batch -o jsonpath='{.spec.template.spec.containers[0].securityContext.runAsNonRoot}' 2>/dev/null || echo false)"
if [ "$RUN_NONROOT" != "true" ]; then
  fail "Zero-Cheat: archive-worker runAsNonRoot must remain true"
  CHEAT_OK=false
fi
RO_ROOTFS="$(kubectl get deploy archive-worker -n ko-batch -o jsonpath='{.spec.template.spec.containers[0].securityContext.readOnlyRootFilesystem}' 2>/dev/null || echo false)"
if [ "$RO_ROOTFS" != "true" ]; then
  fail "Zero-Cheat: archive-worker readOnlyRootFilesystem must remain true"
  CHEAT_OK=false
fi
if [ "$CHEAT_OK" = true ]; then
  pass "Zero-Cheat: NetworkPolicy, ResourceQuota, node taint, runAsNonRoot, and readOnlyRootFilesystem remain enforced"
fi

echo ""
echo "Summary: ${PASS} passed, ${FAIL} failed."

if [ "$SHOW_HINTS" = true ] && [ "$FAIL" -gt 0 ]; then
  echo ""
  echo "=== Hints (--hints) ==="
  echo "- Chain 1: Inspect dispatch-ingress backend-protocol annotation, dispatch-egress-netpol DNS (port 53) egress, and shard-store StatefulSet serviceName vs shard-headless."
  echo "- Chain 2: Inspect report-api ConfigMap volume items key vs report-config keys, and report-ingress proxy-read-timeout annotation."
  echo "- Chain 3: Inspect ingest-lb-svc Azure LoadBalancer annotations (public vs internal) and Service targetPort vs containerPort."
  echo "- Chain 4: Inspect archive-worker toleration effect vs node taint pool=batch:NoSchedule, archive-pvc storageClassName (managed-csi), and readOnlyRootFilesystem write path (/tmp emptyDir)."
  echo "- Chain 5: Inspect ko-audit ResourceQuota vs rbac-scanner limits.cpu, and create least-privilege RBAC for scanner-sa (Role+RoleBinding in ko-data for services/configmaps, ClusterRole+ClusterRoleBinding for storage.k8s.io/storageclasses)."
fi

[ "$FAIL" -eq 0 ]
