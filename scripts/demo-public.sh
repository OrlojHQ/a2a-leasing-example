#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck disable=SC1091
source "$ROOT/.env" 2>/dev/null || true

ORLOJ_URL="${ORLOJ_URL:-http://localhost:8080}"
SYSTEM="${ORLOJ_PUBLIC_AGENT_SYSTEM:-legal-glossary}"

echo "Invoking PUBLIC AgentSystem '${SYSTEM}' without bearer token..."
echo "(Works even when ORLOJ_API_TOKEN is set — spec.a2a.auth=public)"
HTTP_CODE=$(curl -s -o /tmp/a2a-public.json -w "%{http_code}" \
  -X POST "${ORLOJ_URL}/v1/agent-systems/${SYSTEM}/a2a" \
  -H "Content-Type: application/json" \
  -d '{
    "jsonrpc": "2.0",
    "id": "public-demo",
    "method": "tasks/send",
    "params": {
      "id": "public-task-001",
      "message": {
        "role": "user",
        "parts": [{"type": "text", "text": "What does indemnification mean in a contract?"}]
      }
    }
  }')

echo "HTTP status: ${HTTP_CODE}"
python3 -m json.tool /tmp/a2a-public.json
echo

if [[ "${HTTP_CODE}" != "200" ]]; then
  echo "Public invoke failed." >&2
  exit 1
fi

TASK_ID="public-task-001"
echo "Polling tasks/get until terminal state..."
for _ in $(seq 1 30); do
  RESULT=$(curl -s -X POST "${ORLOJ_URL}/v1/agent-systems/${SYSTEM}/a2a" \
    -H "Content-Type: application/json" \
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
