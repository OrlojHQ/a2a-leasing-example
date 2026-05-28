#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck disable=SC1091
source "$ROOT/.env" 2>/dev/null || true

ORLOJ_URL="${ORLOJ_URL:-http://localhost:8080}"
VAULT="${ORLOJ_AGENT_SYSTEM:-legal-vault}"
PUBLIC="${ORLOJ_PUBLIC_AGENT_SYSTEM:-legal-glossary}"

fetch_card() {
  local system="$1"
  local label="$2"
  local url="${ORLOJ_URL}/v1/agent-systems/${system}/.well-known/agent-card.json"
  echo "=== ${label} (${system}) ==="
  echo "GET ${url}"
  HTTP_CODE=$(curl -s -o "/tmp/a2a-card-${system}.json" -w "%{http_code}" "${url}")
  echo "HTTP status: ${HTTP_CODE}"
  if [[ "${HTTP_CODE}" != "200" ]]; then
    cat "/tmp/a2a-card-${system}.json"
    echo >&2
    echo "Failed to fetch card for ${system}" >&2
    return 1
  fi
  python3 -m json.tool "/tmp/a2a-card-${system}.json"
  echo
}

fetch_card "${PUBLIC}" "Public system (spec.a2a.auth=public — card has no authentication block)"
fetch_card "${VAULT}" "Premium system (spec.a2a.auth=bearer — card advertises bearer when auth is on)"

echo "=== A2A registry (unauthenticated) ==="
echo "GET ${ORLOJ_URL}/v1/a2a/agents"
curl -s "${ORLOJ_URL}/v1/a2a/agents" | python3 -m json.tool
