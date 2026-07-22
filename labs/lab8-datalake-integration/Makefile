# Lab 8 — Data-lake integration (RustFS + DuckDB)
COMPOSE := docker compose

.DEFAULT_GOAL := help

.PHONY: help
help: ## Show available targets
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | \
		awk 'BEGIN{FS=":.*?## "}{printf "  \033[36m%-10s\033[0m %s\n", $$1, $$2}'

.PHONY: up
up: ## Start RustFS + mc + DuckDB, wait for ready, and pre-install DuckDB's httpfs
	$(COMPOSE) up -d
	@echo "==> Waiting for RustFS to report ready..."
	@for i in $$(seq 1 60); do \
		if $(COMPOSE) exec -T mc mc ready rfs >/dev/null 2>&1; then echo "==> RustFS is ready."; break; fi; \
		sleep 2; \
	done
	@echo "==> Pre-installing DuckDB's httpfs extension (needs internet, one-time)..."
	@$(COMPOSE) exec -T duckdb duckdb -c "INSTALL httpfs; LOAD httpfs; SELECT 'httpfs ready';" >/dev/null 2>&1 \
		&& echo "==> DuckDB httpfs ready." \
		|| echo "!! httpfs install failed (need internet on first run)."

.PHONY: down
down: ## Stop the containers (keep volumes)
	$(COMPOSE) down

.PHONY: demo
demo: ## Run the guided walkthrough
	@bash scripts/demo.sh

.PHONY: verify
verify: ## Run automated checks (prints PASS/FAIL)
	@bash scripts/verify.sh

.PHONY: query
query: ## Run a sample DuckDB query against the lake (needs 'make demo' data present)
	@$(COMPOSE) exec -T duckdb duckdb -c "LOAD httpfs; SET s3_endpoint='rustfs:9000'; SET s3_url_style='path'; SET s3_use_ssl=false; SET s3_access_key_id='rustfsadmin'; SET s3_secret_access_key='rustfsadmin'; SET s3_region='us-east-1'; SELECT * FROM read_parquet('s3://lake/events.parquet') LIMIT 10;"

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
clean: ## Stop the containers and delete volumes
	$(COMPOSE) down -v
