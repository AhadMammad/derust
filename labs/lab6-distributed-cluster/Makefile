# Lab 6 — Distributed cluster
COMPOSE := docker compose

.DEFAULT_GOAL := help

.PHONY: help
help: ## Show available targets
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | \
		awk 'BEGIN{FS=":.*?## "}{printf "  \033[36m%-10s\033[0m %s\n", $$1, $$2}'

.PHONY: up
up: ## Start the 4-node cluster and wait until it converges (may take a minute)
	$(COMPOSE) up -d
	@echo "==> Waiting for the cluster to converge (nodes retry until peers resolve)..."
	@for i in $$(seq 1 90); do \
		if $(COMPOSE) exec -T mc mc ready rfs >/dev/null 2>&1; then \
			echo "==> Cluster is ready."; exit 0; \
		fi; \
		sleep 3; \
	done; \
	echo "!! Cluster not ready in time"; $(COMPOSE) ps; exit 1

.PHONY: down
down: ## Stop the cluster (keep volumes)
	$(COMPOSE) down

.PHONY: demo
demo: ## Run the guided walkthrough (write data, stop a node, keep reading)
	@bash scripts/demo.sh

.PHONY: verify
verify: ## Run automated checks (prints PASS/FAIL)
	@bash scripts/verify.sh

.PHONY: nodes
nodes: ## Show each node's status
	@$(COMPOSE) ps

.PHONY: ui
ui: ## Print the web console URL
	@echo "RustFS console: http://localhost:9001  (login: rustfsadmin / rustfsadmin)"

.PHONY: shell
shell: ## Open a shell in the mc client container
	$(COMPOSE) exec mc sh

.PHONY: logs
logs: ## Follow container logs
	$(COMPOSE) logs -f

.PHONY: clean
clean: ## Stop the cluster and delete volumes
	$(COMPOSE) down -v
