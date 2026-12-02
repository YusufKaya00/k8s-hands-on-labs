#!/usr/bin/env bash
set -uo pipefail

SHOW_HINTS=false
for arg in "$@"; do
  case "$arg" in
    --hints) SHOW_HINTS=true ;;
  esac
done

PASS=0
FAIL=0

pass() { echo "[PASS] $1"; PASS=$((PASS + 1)); }
fail() { echo "[FAIL] $1"; FAIL=$((FAIL + 1)); }

echo "=== FluxMesh v1.0 Verification ==="

# 1. Pricing endpoint (gateway-api -> pricing-svc)
CODE=$(curl -sS -o /dev/null -w "%{http_code}" --max-time 5 -H "Host: fluxmesh.local" http://127.0.0.1/pricing/quote || echo "000")
if [ "$CODE" = "200" ]; then
  pass "GET /pricing/quote returned HTTP 200"
else
  fail "GET /pricing/quote returned HTTP $CODE (expected 200)"
fi

# 2. Upload endpoint (1.5MB POST) + runAsNonRoot zero-cheat
UPLOAD_NONROOT=$(kubectl get deploy upload-api -n flux-edge -o jsonpath='{.spec.template.spec.securityContext.runAsNonRoot}' 2>/dev/null || echo "")
if [ "$UPLOAD_NONROOT" = "true" ]; then
  pass "upload-api enforces securityContext.runAsNonRoot=true"
else
  fail "upload-api securityContext.runAsNonRoot is not true"
fi

TMP_PAYLOAD=$(mktemp)
dd if=/dev/zero bs=1024 count=1536 2>/dev/null | tr '\0' 'a' > "$TMP_PAYLOAD"
UPLOAD_CODE=$(curl -sS -o /dev/null -w "%{http_code}" --max-time 8 -X POST \
  -H "Host: fluxmesh.local" -H "Content-Type: application/octet-stream" \
  --data-binary "@$TMP_PAYLOAD" http://127.0.0.1/upload/check || echo "000")
rm -f "$TMP_PAYLOAD"
if [ "$UPLOAD_CODE" = "200" ]; then
  pass "POST /upload/check (1.5MB) returned HTTP 200"
else
  fail "POST /upload/check (1.5MB) returned HTTP $UPLOAD_CODE (expected 200)"
fi

# 3. Inventory endpoint + NetworkPolicy zero-cheat
NETPOL_EXISTS=$(kubectl get networkpolicy inventory-egress-netpol -n flux-core -o name 2>/dev/null || echo "")
if [ -n "$NETPOL_EXISTS" ]; then
  pass "NetworkPolicy inventory-egress-netpol is enforced in flux-core"
else
  fail "NetworkPolicy inventory-egress-netpol is missing in flux-core"
fi

INV_CODE=$(curl -sS -o /dev/null -w "%{http_code}" --max-time 6 -H "Host: fluxmesh.local" http://127.0.0.1/inventory/items || echo "000")
if [ "$INV_CODE" = "200" ]; then
  pass "GET /inventory/items returned HTTP 200"
else
  fail "GET /inventory/items returned HTTP $INV_CODE (expected 200)"
fi

# 4. config-watcher in flux-ops + LimitRange zero-cheat
LR_EXISTS=$(kubectl get limitrange ops-container-limits -n flux-ops -o name 2>/dev/null || echo "")
if [ -n "$LR_EXISTS" ]; then
  pass "LimitRange ops-container-limits is enforced in flux-ops"
else
  fail "LimitRange ops-container-limits is missing in flux-ops"
fi

WATCHER_READY=$(kubectl get deploy config-watcher -n flux-ops -o jsonpath='{.status.readyReplicas}' 2>/dev/null || echo "0")
if [ "${WATCHER_READY:-0}" -ge 1 ]; then
  pass "config-watcher deployment is Ready in flux-ops"
else
  fail "config-watcher deployment is not Ready in flux-ops"
fi

echo "-----------------------------------"
echo "Summary: $PASS passed, $FAIL failed"

if [ "$SHOW_HINTS" = true ] && [ "$FAIL" -gt 0 ]; then
  echo ""
  echo "=== Hints ==="
  echo "1. Chain 1 (/pricing/quote): Check Ingress className in flux-edge, then check pricing-svc targetPort in flux-core."
  echo "2. Chain 2 (/upload/check): Check upload-api pod securityContext (runAsUser vs runAsNonRoot), then check upload-ingress annotations."
  echo "3. Chain 3 (/inventory/items): Check inventory-api secretKeyRef key name, then check inventory-egress-netpol DNS egress (port 53)."
  echo "4. Chain 4 (config-watcher): Check ReplicaSet events in flux-ops (LimitRange max resources, then serviceAccountName)."
fi

[ "$FAIL" -eq 0 ]
