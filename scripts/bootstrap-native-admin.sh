#!/usr/bin/env bash
# Create the first native admin when --auth-mode=native and setup_required.
# Protected APIs (including orlojctl apply with ORLOJ_API_TOKEN) return
# "admin setup required" until this completes.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
ENV_FILE="${ROOT}/.env"

# shellcheck disable=SC1091
set -a
source "${ENV_FILE}" 2>/dev/null || true
set +a

ORLOJ_URL="${ORLOJ_URL:-http://localhost:8080}"

if [[ "${ORLOJ_AUTH_MODE:-off}" != "native" ]]; then
  exit 0
fi

if ! curl -sf "${ORLOJ_URL}/healthz" >/dev/null 2>&1; then
  echo "orlojd is not reachable at ${ORLOJ_URL}" >&2
  exit 1
fi

AUTH_CONFIG=$(curl -sf "${ORLOJ_URL}/v1/auth/config")
SETUP_REQUIRED=$(python3 -c "import json,sys; print(json.load(sys.stdin).get('setup_required', False))" <<<"${AUTH_CONFIG}")

if [[ "${SETUP_REQUIRED}" != "True" && "${SETUP_REQUIRED}" != "true" ]]; then
  exit 0
fi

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

USERNAME="${ORLOJ_ADMIN_USERNAME:-admin}"
PASSWORD="${ORLOJ_ADMIN_PASSWORD:-}"

if [[ -z "${PASSWORD}" ]]; then
  PASSWORD=$(openssl rand -hex 16)
  set_env_var "ORLOJ_ADMIN_USERNAME" "${USERNAME}"
  set_env_var "ORLOJ_ADMIN_PASSWORD" "${PASSWORD}"
  echo "Generated ORLOJ_ADMIN_USERNAME / ORLOJ_ADMIN_PASSWORD in .env (native web login)"
fi

SETUP_BODY=$(python3 -c "import json,sys; print(json.dumps({'username': sys.argv[1], 'password': sys.argv[2]}))" "${USERNAME}" "${PASSWORD}")

if [[ -n "${ORLOJ_SETUP_TOKEN:-}" ]]; then
  SETUP_BODY=$(python3 -c "import json,sys; b=json.loads(sys.argv[1]); b['setup_token']=sys.argv[2]; print(json.dumps(b))" "${SETUP_BODY}" "${ORLOJ_SETUP_TOKEN}")
fi

HTTP_CODE=$(curl -s -o /tmp/orloj-auth-setup.json -w "%{http_code}" \
  -X POST "${ORLOJ_URL}/v1/auth/setup" \
  -H "Content-Type: application/json" \
  -d "${SETUP_BODY}")

if [[ "${HTTP_CODE}" != "201" && "${HTTP_CODE}" != "200" ]]; then
  echo "Native admin bootstrap failed (HTTP ${HTTP_CODE}):" >&2
  cat /tmp/orloj-auth-setup.json >&2
  echo >&2
  echo "Complete setup in the browser at ${ORLOJ_URL} or fix ORLOJ_ADMIN_* / ORLOJ_SETUP_TOKEN in .env" >&2
  exit 1
fi

echo "Native admin created (${USERNAME}). Web console: ${ORLOJ_URL} — sign in with ORLOJ_ADMIN_* from .env"
