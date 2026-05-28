#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
ENV_FILE="${ROOT}/.env"

if [[ ! -f "${ENV_FILE}" ]]; then
  cp "${ROOT}/.env.example" "${ENV_FILE}"
  echo "Created ${ENV_FILE} from .env.example"
fi

# shellcheck disable=SC1091
set -a
source "${ENV_FILE}" 2>/dev/null || true
set +a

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

if [[ -z "${ORLOJ_API_TOKEN:-}" ]]; then
  ADMIN_TOKEN=$(openssl rand -hex 32)
  set_env_var "ORLOJ_API_TOKEN" "${ADMIN_TOKEN}"
  export ORLOJ_API_TOKEN="${ADMIN_TOKEN}"
  echo "Generated ORLOJ_API_TOKEN (admin bootstrap for orlojd + orlojctl)"
else
  echo "Using existing ORLOJ_API_TOKEN from .env"
fi

echo "Restarting orlojd with instance auth enabled..."
docker compose -f "${ROOT}/docker-compose.yml" up -d orlojd

echo "Waiting for orlojd..."
for _ in $(seq 1 30); do
  if curl -sf "${ORLOJ_URL:-http://localhost:8080}/healthz" >/dev/null 2>&1; then
    break
  fi
  sleep 2
done

if [[ "${ORLOJ_AUTH_MODE:-off}" == "native" ]]; then
  echo "Bootstrapping native admin (required before apply when auth-mode=native)..."
  "${ROOT}/scripts/bootstrap-native-admin.sh"
  # shellcheck disable=SC1091
  set -a
  source "${ENV_FILE}" 2>/dev/null || true
  set +a
fi

echo "Applying manifests with admin token..."
make -C "${ROOT}" apply

echo
echo "Ops auth enabled. Mint a lessee key with: make setup-paywall (or make mint-subscription)"
echo
if [[ "${ORLOJ_AUTH_MODE:-off}" == "native" ]]; then
  echo "Web console: open http://localhost:8080 and sign in with ORLOJ_ADMIN_USERNAME / ORLOJ_ADMIN_PASSWORD from .env."
else
  echo "Web console: with ORLOJ_API_TOKEN set, the UI needs login — set ORLOJ_AUTH_MODE=native in .env,"
  echo "run 'docker compose up -d orlojd', then open http://localhost:8080 to create your admin user."
  echo "(CLI demos and orlojctl still use ORLOJ_API_TOKEN from .env; lessees use LEGALVAULT_SUBSCRIPTION_KEY.)"
fi
