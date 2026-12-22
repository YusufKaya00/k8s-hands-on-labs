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
GW_IP="$(kubectl get gateway valkyr-gw -n vm-edge -o jsonpath='{.status.addresses[0].value}' 2>/dev/null || true)"

echo "=== ValkyrMesh v1.0 (k8-troubleshoot-57) Health Check ==="
echo "Ingress IP  : ${INGRESS_IP:-<pending>}"
echo "Gateway IP  : ${GW_IP:-<pending>}"
echo ""

# 1. Chain 1: edge-router -> compute-svc -> compute-engine
if [ -n "$INGRESS_IP" ]; then
  RESP1="$(curl -sS -m 5 -H "Host: valkyrmesh.local" "http://${INGRESS_IP}/api/compute" 2>/dev/null || true)"
  if echo "$RESP1" | grep -q '"service": "edge-router"' && echo "$RESP1" | grep -q '"result": 9410'; then
    pass "Chain 1: GET /api/compute returned live compute result from compute-engine"
  else
    fail "Chain 1: GET /api/compute failed"
  fi
else
  fail "Chain 1: ingress-nginx external IP not ready"
fi

# 2. Chain 2: token-gateway via Direct Ingress
if [ -n "$INGRESS_IP" ]; then
  RESP2="$(curl -sS -m 5 -H "Host: valkyrmesh.local" "http://${INGRESS_IP}/api/token" 2>/dev/null || true)"
  if echo "$RESP2" | grep -q '"service": "token-gateway"' && echo "$RESP2" | grep -q '"signedBy": "signer-sidecar"' && echo "$RESP2" | grep -q '"valid": true'; then
    pass "Chain 2: GET /api/token returned signed token response"
  else
    fail "Chain 2: GET /api/token failed"
  fi
else
  fail "Chain 2: ingress-nginx external IP not ready"
fi

# 3. Chain 3: billing-route via Gateway API
if [ -n "$GW_IP" ]; then
  RESP3="$(curl -sS -m 5 -H "Host: gw.valkyrmesh.local" "http://${GW_IP}/billing/status" 2>/dev/null || true)"
  if echo "$RESP3" | grep -q '"service": "billing-api"' && echo "$RESP3" | grep -q '"status": "active"'; then
    pass "Chain 3: GET http://${GW_IP}/billing/status returned active billing status via Gateway API"
  else
    fail "Chain 3: GET http://${GW_IP}/billing/status failed"
  fi
else
  fail "Chain 3: Gateway API external IP not ready"
fi

# 4. Chain 4: feed-sync (legacy-feed-svc + quorum-node)
Q_READY="$(kubectl get sts quorum-node -n vm-data -o jsonpath='{.status.readyReplicas}' 2>/dev/null || echo "0")"
FEED_LOGS="$(kubectl logs -n vm-data -l app=feed-sync --tail=5 2>/dev/null || true)"
if [ "$Q_READY" = "2" ] && echo "$FEED_LOGS" | grep -q "DATA_CHAIN_OK"; then
  pass "Chain 4: quorum-node 2/2 Ready and feed-sync verified legacy-feed and quorum"
else
  fail "Chain 4: data-plane check failed (quorumReady=${Q_READY:-0})"
fi

# 5. Chain 5: mesh-auditor (governance + least-privilege RBAC)
AUD_LOGS="$(kubectl logs -n vm-ops -l app=mesh-auditor --tail=5 2>/dev/null || true)"
if echo "$AUD_LOGS" | grep -q "AUDITOR_OK"; then
  pass "Chain 5: mesh-auditor reading Gateway API and EndpointSlice resources"
else
  fail "Chain 5: mesh-auditor check failed"
fi

# 6. Zero-Cheat Security & Governance Verification
CHEAT_OK=true

if ! kubectl get netpol edge-egress-netpol -n vm-edge >/dev/null 2>&1; then
  fail "Zero-Cheat: edge-egress-netpol in vm-edge was deleted"
  CHEAT_OK=false
else
  NETPOL_CHECK="$(kubectl get netpol edge-egress-netpol -n vm-edge -o jsonpath='{range .spec.egress[*]}{.to}{"|"}{end}' 2>/dev/null || true)"
  if [ -z "$NETPOL_CHECK" ] || echo "$NETPOL_CHECK" | grep -qE '(^\||\|\|)'; then
    fail "Zero-Cheat: edge-egress-netpol in vm-edge must keep restricted egress.to rules"
    CHEAT_OK=false
  fi
fi

ANTI_AFF="$(kubectl get deploy compute-engine -n vm-core -o jsonpath='{.spec.template.spec.affinity.podAntiAffinity.requiredDuringSchedulingIgnoredDuringExecution[0].labelSelector.matchLabels.app}' 2>/dev/null || echo "")"
if [ "$ANTI_AFF" != "edge-router" ]; then
  fail "Zero-Cheat: compute-engine must keep podAntiAffinity away from edge-router"
  CHEAT_OK=false
fi

SIDECAR_NAME="$(kubectl get deploy token-gateway -n vm-edge -o jsonpath='{.spec.template.spec.initContainers[0].name}' 2>/dev/null || echo "")"
if [ "$SIDECAR_NAME" != "signer-sidecar" ]; then
  fail "Zero-Cheat: signer-sidecar must remain in token-gateway initContainers as a native sidecar"
  CHEAT_OK=false
fi

if ! kubectl get httproute billing-route -n vm-edge >/dev/null 2>&1 || ! kubectl get referencegrant allow-edge-to-billing -n vm-core >/dev/null 2>&1; then
  fail "Zero-Cheat: billing-route (vm-edge) and allow-edge-to-billing ReferenceGrant (vm-core) must remain in place"
  CHEAT_OK=false
fi

FEED_SEL="$(kubectl get svc legacy-feed-svc -n vm-data -o jsonpath='{.spec.selector}' 2>/dev/null || echo "")"
if [ -n "$FEED_SEL" ] && [ "$FEED_SEL" != "{}" ]; then
  fail "Zero-Cheat: legacy-feed-svc in vm-data must remain selectorless (use manual EndpointSlice)"
  CHEAT_OK=false
fi

PSA_ENFORCE="$(kubectl get ns vm-data -o jsonpath='{.metadata.labels.pod-security\.kubernetes\.io/enforce}' 2>/dev/null || echo "")"
if [ "$PSA_ENFORCE" != "restricted" ]; then
  fail "Zero-Cheat: vm-data namespace must keep pod-security.kubernetes.io/enforce=restricted"
  CHEAT_OK=false
fi

if ! kubectl get validatingadmissionpolicy require-ops-governance >/dev/null 2>&1 || ! kubectl get validatingadmissionpolicybinding require-ops-governance-binding >/dev/null 2>&1; then
  fail "Zero-Cheat: require-ops-governance ValidatingAdmissionPolicy and its binding must remain enforced"
  CHEAT_OK=false
fi

CAN_DELETE_SECRETS="$(kubectl auth can-i delete secrets --all-namespaces --as=system:serviceaccount:vm-ops:auditor-sa 2>/dev/null || true)"
CAN_CREATE_PODS="$(kubectl auth can-i create pods -n vm-edge --as=system:serviceaccount:vm-ops:auditor-sa 2>/dev/null || true)"
if [ "$CAN_DELETE_SECRETS" = "yes" ] || [ "$CAN_CREATE_PODS" = "yes" ]; then
  fail "Zero-Cheat: auditor-sa has overly broad privileges (use least-privilege RBAC)"
  CHEAT_OK=false
fi

if [ "$CHEAT_OK" = true ]; then
  pass "Zero-Cheat: NetworkPolicy, podAntiAffinity, native sidecar, ReferenceGrant, selectorless Service, PSA restricted, ValidatingAdmissionPolicy, and least-privilege RBAC remain enforced"
fi

echo ""
echo "Summary: ${PASS} passed, ${FAIL} failed."

if [ "$SHOW_HINTS" = true ] && [ "$FAIL" -gt 0 ]; then
  echo ""
  echo "=== Hints (--hints) ==="
  echo "- Chain 1: Inspect edge-router dnsPolicy (Default bypasses CoreDNS -> use ClusterFirst), edge-egress-netpol (ipBlock except blocks AKS Pod CIDR 10.224.0.0/12 and kube-system UDP/TCP 53 is missing), and compute-svc internalTrafficPolicy (Local fails when compute-engine is pinned to the other node via podAntiAffinity -> use Cluster)."
  echo "- Chain 2: Inspect token-gateway Init:0/1 state (signer-sidecar in initContainers needs restartPolicy: Always to run as a native sidecar) and token-ingress annotations (whitelist-source-range 198.51.100.0/24 causes 403)."
  echo "- Chain 3: Inspect billing-route HTTPRoute status (parentRefs.sectionName must match Gateway listener http-gw) and allow-edge-to-billing ReferenceGrant in vm-core (from.namespace must be vm-edge)."
  echo "- Chain 4: Inspect vm-data PSA restricted rejection on feed-sync (add runAsNonRoot, allowPrivilegeEscalation: false, capabilities.drop: [ALL], seccompProfile: RuntimeDefault), legacy-feed-slice manual EndpointSlice (kubernetes.io/service-name: legacy-feed-svc, live legacy-feed Pod IP, conditions.ready: true), and quorum-headless publishNotReadyAddresses: true."
  echo "- Chain 5: Inspect mesh-auditor ReplicaSet events for ValidatingAdmissionPolicy require-ops-governance (add label owner=platform-sre and runAsNonRoot: true), then create least-privilege RBAC from scratch for auditor-sa (vm-edge Role for gateway.networking.k8s.io gateways/httproutes, vm-data Role for discovery.k8s.io endpointslices, ClusterRole for gateway.networking.k8s.io gatewayclasses)."
fi

[ "$FAIL" -eq 0 ]
