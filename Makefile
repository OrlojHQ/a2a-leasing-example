.PHONY: up down logs build-wasm apply demo-discovery demo-public demo-blocked demo-paid demo-langchain
.PHONY: mint-subscription setup-paywall setup-ops-auth demo-control-plane-blocked

build-wasm: ## Build the proprietary legal corpus WASM tool
	cd orloj/tool-legal-corpus && GOOS=wasip1 GOARCH=wasm go build -o legal_corpus.wasm .
	@if docker compose ps --status running orlojd 2>/dev/null | grep -q orlojd; then \
		echo "Restarting orlojd to reload WASM module..."; \
		docker compose restart orlojd; \
	fi

up: build-wasm ## Build WASM, pull orlojd image, start stack
	docker compose up -d

down: ## Stop stack
	docker compose down

logs: ## Tail orlojd logs
	docker compose logs -f orlojd

apply: ## Apply all Orloj manifests (requires orlojctl v0.17.0+ on PATH)
	@set -a; [ -f .env ] && . ./.env; set +a; \
	if [ "$${ORLOJ_AUTH_MODE:-off}" = "native" ]; then \
		./scripts/bootstrap-native-admin.sh; \
		set -a; [ -f .env ] && . ./.env; set +a; \
	fi; \
	if ! command -v orlojctl >/dev/null 2>&1; then \
		echo "orlojctl not found on PATH. Install v0.17.0+:" >&2; \
		echo "  brew tap OrlojHQ/orloj && brew install orlojctl" >&2; \
		echo "  curl -sSfL https://raw.githubusercontent.com/OrlojHQ/orloj/main/scripts/install.sh | sh -s -- v0.17.0" >&2; \
		exit 1; \
	fi; \
	if [ -n "$${ORLOJ_API_TOKEN:-}" ]; then \
		orlojctl apply --api-token "$${ORLOJ_API_TOKEN}" -f ./orloj; \
	else \
		orlojctl apply -f ./orloj; \
	fi

mint-subscription: ## Mint scoped a2a subscription token via POST /v1/tokens
	./scripts/mint-subscription-token.sh

setup-paywall: ## Apply manifests and mint subscription key (writes LEGALVAULT_SUBSCRIPTION_KEY to .env)
	./scripts/setup-paywall.sh

setup-ops-auth: ## Enable instance admin auth (writes ORLOJ_API_TOKEN to .env, restarts orlojd)
	./scripts/setup-ops-auth.sh

demo-discovery: ## Fetch Agent Cards for public + premium systems
	./scripts/demo-discovery.sh

demo-public: ## Invoke public legal-glossary system without token
	./scripts/demo-public.sh

demo-blocked: ## Attempt A2A invoke without token (expect 401)
	./scripts/demo-blocked.sh

demo-paid: ## Authenticated A2A invoke with tasks/get polling
	./scripts/demo-paid.sh

demo-control-plane-blocked: ## Verify subscription token cannot access /v1/tools
	./scripts/demo-control-plane-blocked.sh

demo-langchain: ## Run LangChain contract review demo
	./scripts/demo-langchain.sh
