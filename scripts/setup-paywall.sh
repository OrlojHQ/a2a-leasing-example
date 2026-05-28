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

echo "Applying manifests..."
make -C "${ROOT}" apply

# shellcheck disable=SC1091
set -a
source "${ENV_FILE}" 2>/dev/null || true
set +a

if [[ -z "${ORLOJ_API_TOKEN:-}" ]]; then
  echo >&2
  echo "ORLOJ_API_TOKEN is not set — premium A2A invoke will not accept subscription keys." >&2
  echo "Run: make setup-ops-auth   # then re-run make setup-paywall" >&2
  exit 1
fi

echo
"${ROOT}/scripts/mint-subscription-token.sh"
