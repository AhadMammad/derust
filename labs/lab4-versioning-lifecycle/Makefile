# Lab 4 — Versioning & lifecycle
COMPOSE := docker compose

.DEFAULT_GOAL := help

.PHONY: help
help: ## Show available targets
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | \
		awk 'BEGIN{FS=":.*?## "}{printf "  \033[36m%-10s\033[0m %s\n", $$1, $$2}'

.PHONY: up
up: ## Start RustFS + mc client and wait until the S3 API is ready
	$(COMPOSE) up -d
	@echo "==> Waiting for RustFS to report ready..."
	@for i in $$(seq 1 60); do \
		if $(COMPOSE) exec -T mc mc ready rfs >/dev/null 2>&1; then \
			echo "==> RustFS is ready."; exit 0; \
		fi; \
		sleep 2; \
	done; \
	echo "!! RustFS not ready in time"; $(COMPOSE) ps; exit 1

.PHONY: down
down: ## Stop the containers (keep volumes)
	$(COMPOSE) down

.PHONY: demo
demo: ## Run the guided walkthrough
	@bash scripts/demo.sh

.PHONY: verify
verify: ## Run automated checks (prints PASS/FAIL)
	@bash scripts/verify.sh

.PHONY: ui
ui: ## Print the web console URL
	@echo "RustFS console: http://localhost:9001  (login: rustfsadmin / rustfsadmin)"
	@echo "S3 API endpoint: http://localhost:9000"

.PHONY: shell
shell: ## Open a shell in the mc client container (mc alias 'rfs' is preconfigured)
	$(COMPOSE) exec mc sh

.PHONY: logs
logs: ## Follow container logs
	$(COMPOSE) logs -f

.PHONY: clean
clean: ## Stop the containers and delete volumes
	$(COMPOSE) down -v
