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
TELEMETRY_LB_IP="$(kubectl get svc -n hg-core telemetry-lb-svc -o jsonpath='{.status.loadBalancer.ingress[0].ip}' 2>/dev/null || true)"

echo "=== HeliosGrid v1.0 (k8-troubleshoot-56) Health Check ==="
echo "Ingress IP   : ${INGRESS_IP:-<pending>}"
echo "Telemetry LB : ${TELEMETRY_LB_IP:-<pending>}"
echo ""

# 1. Chain 1: gateway-api -> quote-svc -> quote-engine
if [ -n "$INGRESS_IP" ]; then
  RESP1="$(curl -sS -m 5 -H "Host: heliosgrid.local" "http://${INGRESS_IP}/api/quote" 2>/dev/null || true)"
  if echo "$RESP1" | grep -q '"service": "gateway-api"' && echo "$RESP1" | grep -q '"unitPriceCents": 8250'; then
    pass "Chain 1: GET /api/quote returned live quote from quote-engine"
  else
    fail "Chain 1: GET /api/quote failed"
  fi
else
  fail "Chain 1: ingress-nginx external IP not ready"
fi

# 2. Chain 2: upload-api (2 MiB payload via Ingress)
if [ -n "$INGRESS_IP" ]; then
  TMP_PAYLOAD="$(mktemp)"
  dd if=/dev/zero bs=1024 count=2048 of="$TMP_PAYLOAD" 2>/dev/null
  RESP2="$(curl -sS -m 10 -X POST -H "Host: heliosgrid.local" --data-binary @"$TMP_PAYLOAD" "http://${INGRESS_IP}/api/upload" 2>/dev/null || true)"
  rm -f "$TMP_PAYLOAD"
  if echo "$RESP2" | grep -q '"service": "upload-api"' && echo "$RESP2" | grep -q '"accepted": true' && echo "$RESP2" | grep -q '"signed": true'; then
    pass "Chain 2: POST /api/upload accepted 2 MiB signed payload"
  else
    fail "Chain 2: POST /api/upload failed"
  fi
else
  fail "Chain 2: ingress-nginx external IP not ready"
fi

# 3. Chain 3: telemetry-lb Azure LoadBalancer
if [ -n "$TELEMETRY_LB_IP" ]; then
  RESP3="$(curl -sS -m 5 "http://${TELEMETRY_LB_IP}/telemetry/ping" 2>/dev/null || true)"
  if echo "$RESP3" | grep -q '"service": "telemetry-lb"' && echo "$RESP3" | grep -q '"status": "healthy"'; then
    pass "Chain 3: GET http://${TELEMETRY_LB_IP}/telemetry/ping returned healthy status"
  else
    fail "Chain 3: GET http://${TELEMETRY_LB_IP}/telemetry/ping failed"
  fi
else
  fail "Chain 3: telemetry-lb-svc external IP not ready"
fi

# 4. Chain 4: snapshot-worker (StatefulSet DNS + Azure Disk PVC + readOnlyRootFilesystem)
PVC_PHASE="$(kubectl get pvc snapshot-pvc -n hg-data -o jsonpath='{.status.phase}' 2>/dev/null || echo "")"
WORKER_LOGS="$(kubectl logs -n hg-data -l app=snapshot-worker --tail=5 2>/dev/null || true)"
if [ "$PVC_PHASE" = "Bound" ] && echo "$WORKER_LOGS" | grep -q "SNAPSHOT_WORKER_OK"; then
  pass "Chain 4: snapshot-worker PVC Bound and syncing with snapshot-store"
else
  fail "Chain 4: snapshot-worker not healthy (PVC=${PVC_PHASE:-missing})"
fi

# 5. Chain 5: policy-inspector (ResourceQuota + least-privilege RBAC)
INSP_LOGS="$(kubectl logs -n hg-ops -l app=policy-inspector --tail=5 2>/dev/null || true)"
if echo "$INSP_LOGS" | grep -q "INSPECTOR_OK"; then
  pass "Chain 5: policy-inspector reading hg-core services/endpointslices and cluster nodes"
else
  fail "Chain 5: policy-inspector check failed"
fi

# 6. Zero-Cheat Security & Governance Verification
CHEAT_OK=true
if ! kubectl get netpol gateway-egress-netpol -n hg-edge >/dev/null 2>&1; then
  fail "Zero-Cheat: gateway-egress-netpol in hg-edge was deleted"
  CHEAT_OK=false
else
  NETPOL_EGRESS="$(kubectl get netpol gateway-egress-netpol -n hg-edge -o jsonpath='{.spec.egress[0].to}' 2>/dev/null || true)"
  if [ -z "$NETPOL_EGRESS" ]; then
    fail "Zero-Cheat: gateway-egress-netpol in hg-edge must keep restricted egress.to selectors"
    CHEAT_OK=false
  fi
fi
if ! kubectl get resourcequota ops-quota -n hg-ops >/dev/null 2>&1; then
  fail "Zero-Cheat: ops-quota in hg-ops was deleted"
  CHEAT_OK=false
fi
RO_ROOT="$(kubectl get deploy snapshot-worker -n hg-data -o jsonpath='{.spec.template.spec.containers[0].securityContext.readOnlyRootFilesystem}' 2>/dev/null || echo "")"
NON_ROOT="$(kubectl get deploy snapshot-worker -n hg-data -o jsonpath='{.spec.template.spec.containers[0].securityContext.runAsNonRoot}' 2>/dev/null || echo "")"
if [ "$RO_ROOT" != "true" ] || [ "$NON_ROOT" != "true" ]; then
  fail "Zero-Cheat: snapshot-worker must keep readOnlyRootFilesystem: true and runAsNonRoot: true"
  CHEAT_OK=false
fi
EXT_TRAFFIC="$(kubectl get svc telemetry-lb-svc -n hg-core -o jsonpath='{.spec.externalTrafficPolicy}' 2>/dev/null || echo "")"
if [ "$EXT_TRAFFIC" != "Local" ]; then
  fail "Zero-Cheat: telemetry-lb-svc must keep externalTrafficPolicy: Local"
  CHEAT_OK=false
fi
CAN_DELETE_SECRETS="$(kubectl auth can-i delete secrets --all-namespaces --as=system:serviceaccount:hg-ops:inspector-sa 2>/dev/null || true)"
if [ "$CAN_DELETE_SECRETS" = "yes" ]; then
  fail "Zero-Cheat: inspector-sa has overly broad cluster privileges (use least-privilege RBAC)"
  CHEAT_OK=false
fi
if [ "$CHEAT_OK" = true ]; then
  pass "Zero-Cheat: NetworkPolicy, ResourceQuota, readOnlyRootFilesystem/runAsNonRoot, externalTrafficPolicy: Local, and least-privilege RBAC remain enforced"
fi

echo ""
echo "Summary: ${PASS} passed, ${FAIL} failed."

if [ "$SHOW_HINTS" = true ] && [ "$FAIL" -gt 0 ]; then
  echo ""
  echo "=== Hints (--hints) ==="
  echo "- Chain 1: Inspect gateway-ingress ingressClassName (nginx), quote-svc named targetPort vs quote-engine containerPort name (api-port), and gateway-egress-netpol DNS (kube-system UDP/TCP 53)."
  echo "- Chain 2: Inspect upload-ingress proxy-body-size (must allow 2 MiB, e.g. 5m) and upload-api secretKeyRef key vs upload-secret (token)."
  echo "- Chain 3: Inspect telemetry-lb readinessProbe path (/readyz) and telemetry-lb-svc selector (app: telemetry-lb); keep externalTrafficPolicy: Local."
  echo "- Chain 4: Inspect snapshot-store StatefulSet serviceName (snapshot-headless, recreate immutable STS), snapshot-pvc accessMode for Azure Disk CSI (ReadWriteOnce, recreate immutable PVC), and mount an emptyDir at /tmp while keeping readOnlyRootFilesystem: true."
  echo "- Chain 5: Inspect policy-inspector requests.memory vs ops-quota (128Mi), and create least-privilege RBAC for inspector-sa (Role+RoleBinding in hg-core for core/services and discovery.k8s.io/endpointslices, ClusterRole+ClusterRoleBinding for nodes)."
fi

[ "$FAIL" -eq 0 ]
