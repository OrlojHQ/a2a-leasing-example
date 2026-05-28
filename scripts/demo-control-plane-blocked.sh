#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck disable=SC1091
source "$ROOT/.env" 2>/dev/null || true

ORLOJ_URL="${ORLOJ_URL:-http://localhost:8080}"

if [[ -z "${LEGALVAULT_SUBSCRIPTION_KEY:-}" ]]; then
  echo "LEGALVAULT_SUBSCRIPTION_KEY is not set. Run make mint-subscription first." >&2
  exit 1
fi

echo "Attempting GET /v1/tools with lessee subscription token (should be forbidden)..."
HTTP_CODE=$(curl -s -o /tmp/a2a-cp-blocked.json -w "%{http_code}" \
  -H "Authorization: Bearer ${LEGALVAULT_SUBSCRIPTION_KEY}" \
  "${ORLOJ_URL}/v1/tools")

echo "HTTP status: ${HTTP_CODE}"
cat /tmp/a2a-cp-blocked.json
echo

if [[ "${HTTP_CODE}" != "403" ]]; then
  echo "Expected 403 Forbidden — a2a-role tokens must not access the control plane." >&2
  exit 1
fi

echo "Verified: subscription token cannot access Orloj control plane APIs."
