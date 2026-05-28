#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck disable=SC1091
source "$ROOT/.env" 2>/dev/null || true

ORLOJ_URL="${ORLOJ_URL:-http://localhost:8080}"
SYSTEM="${ORLOJ_AGENT_SYSTEM:-legal-vault}"

if [[ -z "${LEGALVAULT_SUBSCRIPTION_KEY:-}" ]]; then
  echo "LEGALVAULT_SUBSCRIPTION_KEY is not set — running without auth (localhost default)." >&2
  AUTH_HEADER=()
else
  AUTH_HEADER=(-H "Authorization: Bearer ${LEGALVAULT_SUBSCRIPTION_KEY}")
fi

TASK_ID="paid-demo-$(date +%s)"

echo "Submitting A2A tasks/send to AgentSystem '${SYSTEM}'..."
curl -s -X POST "${ORLOJ_URL}/v1/agent-systems/${SYSTEM}/a2a" \
  -H "Content-Type: application/json" \
  "${AUTH_HEADER[@]}" \
  -d "{
    \"jsonrpc\": \"2.0\",
    \"id\": \"paid-demo\",
    \"method\": \"tasks/send\",
    \"params\": {
      \"id\": \"${TASK_ID}\",
      \"message\": {
        \"role\": \"user\",
        \"parts\": [{
          \"type\": \"text\",
          \"text\": \"Jurisdiction: Delaware\\n\\nReview this indemnification clause for enforceability: Vendor shall indemnify Customer without cap for all third-party claims.\"
        }]
      }
    }
  }" | python3 -m json.tool

echo
echo "Polling tasks/get until terminal state..."
for _ in $(seq 1 60); do
  RESULT=$(curl -s -X POST "${ORLOJ_URL}/v1/agent-systems/${SYSTEM}/a2a" \
    -H "Content-Type: application/json" \
    "${AUTH_HEADER[@]}" \
    -d "{
      \"jsonrpc\": \"2.0\",
      \"id\": \"poll\",
      \"method\": \"tasks/get\",
      \"params\": { \"id\": \"${TASK_ID}\" }
    }")
  STATE=$(echo "$RESULT" | python3 -c "import sys,json; r=json.load(sys.stdin); print(r.get('result',{}).get('status',{}).get('state',''))")
  echo "  state=${STATE}"
  case "$STATE" in
    completed|failed|canceled|rejected)
      echo "$RESULT" | python3 -m json.tool
      exit 0
      ;;
  esac
  sleep 2
done

echo "Timed out waiting for task ${TASK_ID}" >&2
exit 1
