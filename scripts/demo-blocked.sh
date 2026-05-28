#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck disable=SC1091
source "$ROOT/.env" 2>/dev/null || true

ORLOJ_URL="${ORLOJ_URL:-http://localhost:8080}"
SYSTEM="${ORLOJ_AGENT_SYSTEM:-legal-vault}"

echo "Attempting A2A invoke on PREMIUM system '${SYSTEM}' WITHOUT bearer token..."
echo "(spec.a2a.auth=bearer — invoke must not succeed without a subscription key)"
HTTP_CODE=$(curl -s -o /tmp/a2a-blocked.json -w "%{http_code}" \
  -X POST "${ORLOJ_URL}/v1/agent-systems/${SYSTEM}/a2a" \
  -H "Content-Type: application/json" \
  -d '{
    "jsonrpc": "2.0",
    "id": "blocked-demo",
    "method": "tasks/send",
    "params": {
      "id": "blocked-task-001",
      "message": {
        "role": "user",
        "parts": [{"type": "text", "text": "test"}]
      }
    }
  }')

echo "HTTP status: ${HTTP_CODE}"
cat /tmp/a2a-blocked.json
echo

BLOCKED=$(python3 - <<'PY'
import json
import sys

with open("/tmp/a2a-blocked.json") as f:
    body = json.load(f)

# Middleware rejection (bad token)
# Handler rejection for bearer system without token (JSON-RPC error, often HTTP 200)
if body.get("error"):
    sys.exit(0)
# Unexpected success — task was accepted
if body.get("result"):
    sys.exit(1)
sys.exit(1)
PY
)

if [[ "${HTTP_CODE}" == "401" || "${HTTP_CODE}" == "403" ]]; then
  echo "Paywall verified: unauthenticated invoke blocked (HTTP ${HTTP_CODE})."
  exit 0
fi

if [[ "${BLOCKED}" -eq 0 ]]; then
  echo "Paywall verified: unauthenticated invoke rejected (JSON-RPC error — no task created)."
  exit 0
fi

echo "Invoke was not blocked — premium system accepted the request without a token." >&2
exit 1
