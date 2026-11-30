#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CHART_DIR="${SCRIPT_DIR}/helm/stratopulse"
INGRESS_HOST="$(kubectl get ingress -n pulse-edge checkout-ingress -o jsonpath='{.spec.rules[0].host}' 2>/dev/null || echo 'pulse.local')"

echo ">>> Resetting StratoPulse to initial broken state (host: ${INGRESS_HOST})..."
helm upgrade --install stratopulse "$CHART_DIR" \
  -f "${SCRIPT_DIR}/values-broken.yaml" \
  --set global.ingressHost="$INGRESS_HOST"

echo ">>> Lab reset complete. Start blind triage with: ../check.sh"
