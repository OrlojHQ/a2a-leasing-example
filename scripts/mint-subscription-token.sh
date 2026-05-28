#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
ENV_FILE="${ROOT}/.env"
# shellcheck disable=SC1091
source "${ENV_FILE}" 2>/dev/null || true

ORLOJ_URL="${ORLOJ_URL:-http://localhost:8080}"
SYSTEM="${ORLOJ_AGENT_SYSTEM:-legal-vault}"
TOKEN_NAME="${1:-legalvault-lessee}"

set_env_var() {
  local key="$1"
  local value="$2"
  if grep -q "^${key}=" "${ENV_FILE}"; then
    if [[ "$(uname)" == "Darwin" ]]; then
      sed -i '' "s|^${key}=.*|${key}=${value}|" "${ENV_FILE}"
    else
      sed -i "s|^${key}=.*|${key}=${value}|" "${ENV_FILE}"
    fi
  else
    echo "${key}=${value}" >> "${ENV_FILE}"
  fi
}

echo "Minting a2a subscription token '${TOKEN_NAME}' scoped to AgentSystem '${SYSTEM}'..."

if [[ -n "${ORLOJ_API_TOKEN:-}" ]]; then
  curl -s -o /dev/null -X DELETE "${ORLOJ_URL}/v1/tokens/${TOKEN_NAME}" \
    -H "Authorization: Bearer ${ORLOJ_API_TOKEN}" || true
fi

CURL_ARGS=(-s -w "\n%{http_code}" -X POST "${ORLOJ_URL}/v1/tokens" -H "Content-Type: application/json")
if [[ -n "${ORLOJ_API_TOKEN:-}" ]]; then
  CURL_ARGS+=(-H "Authorization: Bearer ${ORLOJ_API_TOKEN}")
else
  echo "(No ORLOJ_API_TOKEN — minting against open instance auth)"
fi

RESPONSE=$(curl "${CURL_ARGS[@]}" \
  -d "{\"name\":\"${TOKEN_NAME}\",\"role\":\"a2a\",\"a2a_agent_systems\":[\"${SYSTEM}\"]}")

HTTP_CODE=$(echo "$RESPONSE" | tail -n1)
BODY=$(echo "$RESPONSE" | sed '$d')

if [[ "${HTTP_CODE}" != "201" ]]; then
  echo "Failed to mint token (HTTP ${HTTP_CODE}):" >&2
  echo "$BODY" >&2
  if [[ "${HTTP_CODE}" == "401" && -z "${ORLOJ_API_TOKEN:-}" ]]; then
    echo >&2
    echo "Instance auth is enabled — set ORLOJ_API_TOKEN (admin) or run: make setup-ops-auth" >&2
  fi
  exit 1
fi

SUBSCRIPTION_KEY=$(echo "$BODY" | python3 -c "import sys,json; print(json.load(sys.stdin)['token'])")

set_env_var "LEGALVAULT_SUBSCRIPTION_KEY" "${SUBSCRIPTION_KEY}"
export LEGALVAULT_SUBSCRIPTION_KEY="${SUBSCRIPTION_KEY}"

echo
echo "Subscription token minted and saved to ${ENV_FILE}"
echo "  LEGALVAULT_SUBSCRIPTION_KEY=<redacted>"
echo
echo "This token can invoke A2A on '${SYSTEM}' only — not Orloj control plane APIs."
