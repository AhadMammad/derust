# Lab 12 — Hive Metastore catalog on RustFS
COMPOSE := docker compose

.DEFAULT_GOAL := help

.PHONY: help
help: ## Show available targets
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | \
		awk 'BEGIN{FS=":.*?## "}{printf "  \033[36m%-10s\033[0m %s\n", $$1, $$2}'

.PHONY: build
build: ## Build the Spark + Hive-metastore images (first run only; needs internet)
	$(COMPOSE) build

.PHONY: up
up: ## Start the lakehouse stack and wait until RustFS, the warehouse bucket, and the metastore are ready
	$(COMPOSE) up -d
	@echo "==> Waiting for RustFS..."
	@for i in $$(seq 1 60); do $(COMPOSE) exec -T mc mc ready rfs >/dev/null 2>&1 && break; sleep 2; done
	@$(COMPOSE) exec -T mc mc mb --ignore-existing rfs/warehouse >/dev/null 2>&1 || true
	@echo "==> Waiting for the Hive Metastore (thrift :9083)..."
	@for i in $$(seq 1 60); do \
		if $(COMPOSE) exec -T spark bash -c 'exec 3<>/dev/tcp/hive-metastore/9083' 2>/dev/null; then \
			echo "==> Lakehouse is ready."; exit 0; fi; \
		sleep 3; \
	done; \
	echo "!! Metastore not ready in time"; $(COMPOSE) ps; exit 1

.PHONY: demo
demo: ## Run the guided Hive catalog walkthrough (headless spark-submit)
	@bash scripts/demo.sh

.PHONY: verify
verify: ## Run automated checks (prints PASS/FAIL)
	@bash scripts/verify.sh

.PHONY: notebook
notebook: ## Print the JupyterLab URL for the interactive notebook
	@echo "JupyterLab: http://localhost:8888/lab/tree/work/hive-catalog-on-rustfs.ipynb?token=derust"

.PHONY: ui
ui: ## Print the web UIs (Jupyter + RustFS console)
	@echo "JupyterLab:      http://localhost:8888/?token=derust"
	@echo "RustFS console:  http://localhost:9001  (rustfsadmin / rustfsadmin)"

.PHONY: shell
shell: ## Open a shell in the Spark container
	$(COMPOSE) exec spark bash

.PHONY: logs
logs: ## Follow container logs
	$(COMPOSE) logs -f

.PHONY: clean
clean: ## Stop the stack and delete volumes
	$(COMPOSE) down -v
