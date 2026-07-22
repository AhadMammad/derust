# derust — root Makefile. Orchestrates the labs.
# Individual labs live in labs/*/ and each has its own Makefile with the same targets.

# Core object-storage labs (lightweight; driven by the mc client).
LABS := lab1-single-node-basics \
        lab2-erasure-coding \
        lab3-disk-node-failure \
        lab4-versioning-lifecycle \
        lab5-s3-api-features \
        lab6-distributed-cluster \
        lab7-iam-policies \
        lab8-datalake-integration

# Lakehouse labs (heavy: Spark + Hive Metastore + Postgres per lab). Kept separate so
# the core suite stays fast. They share two prebuilt images (see 'make build').
LAKEHOUSE_LABS := lab9-iceberg-tables \
                  lab10-delta-lake-tables \
                  lab11-hudi-tables \
                  lab12-hive-metastore-catalog

ALL_LABS := $(LABS) $(LAKEHOUSE_LABS)

DOCS := $(abspath docs/index.html)

.DEFAULT_GOAL := help

.PHONY: help
help: ## Show this help
	@echo "derust — RustFS object-storage labs"
	@echo ""
	@echo "Targets:"
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | \
		awk 'BEGIN{FS=":.*?## "}{printf "  \033[36m%-14s\033[0m %s\n", $$1, $$2}'
	@echo ""
	@echo "Object-storage labs (cd into each: up/demo/verify/clean):"
	@for l in $(LABS); do echo "  labs/$$l"; done
	@echo ""
	@echo "Lakehouse labs (Spark + Hive Metastore; run 'make build' once first):"
	@for l in $(LAKEHOUSE_LABS); do echo "  labs/$$l"; done

.PHONY: build
build: ## Build the shared lakehouse images (Spark + Hive Metastore); needs internet
	@echo "==> Building derust/spark-lakehouse:local ..."
	docker build -t derust/spark-lakehouse:local images/spark-lakehouse
	@echo "==> Building derust/hive-metastore:local ..."
	docker build --platform linux/amd64 -t derust/hive-metastore:local images/hive-metastore
	@echo "Images built. Now: cd labs/lab9-iceberg-tables && make up demo verify"

.PHONY: docs
docs: ## Print the path to the offline HTML explainer (and try to open it)
	@echo "Open this file in your browser:"
	@echo "  $(DOCS)"
	@# Best-effort auto-open (ignored if the opener is unavailable)
	@command -v open >/dev/null 2>&1 && open "$(DOCS)" || true

.PHONY: verify-all
verify-all: ## Run every lab in sequence: up -> verify -> clean, then summarise
	@echo "==> Running all labs. This starts and tears down each cluster in turn."
	@failed=""; \
	for l in $(LABS); do \
		echo ""; echo "================ $$l ================"; \
		if $(MAKE) -C labs/$$l up verify; then \
			echo "---- $$l: PASS ----"; \
		else \
			echo "---- $$l: FAIL ----"; \
			failed="$$failed $$l"; \
		fi; \
		$(MAKE) -C labs/$$l clean >/dev/null 2>&1 || true; \
	done; \
	echo ""; echo "================ SUMMARY ================"; \
	if [ -z "$$failed" ]; then \
		echo "ALL LABS PASSED"; \
	else \
		echo "FAILED LABS:$$failed"; \
		exit 1; \
	fi

.PHONY: verify-lakehouse
verify-lakehouse: ## Run the lakehouse labs (9-12) in sequence: up -> verify -> clean (heavy; needs 'make build')
	@echo "==> Running the lakehouse labs. Each starts Spark + a Hive Metastore + Postgres."
	@failed=""; \
	for l in $(LAKEHOUSE_LABS); do \
		echo ""; echo "================ $$l ================"; \
		if $(MAKE) -C labs/$$l up verify; then \
			echo "---- $$l: PASS ----"; \
		else \
			echo "---- $$l: FAIL ----"; \
			failed="$$failed $$l"; \
		fi; \
		$(MAKE) -C labs/$$l clean >/dev/null 2>&1 || true; \
	done; \
	echo ""; echo "================ SUMMARY ================"; \
	if [ -z "$$failed" ]; then echo "ALL LAKEHOUSE LABS PASSED"; else echo "FAILED LABS:$$failed"; exit 1; fi

.PHONY: clean-all
clean-all: ## Tear down every lab (stop containers + delete volumes)
	@for l in $(ALL_LABS); do \
		echo "==> cleaning labs/$$l"; \
		$(MAKE) -C labs/$$l clean >/dev/null 2>&1 || true; \
	done
	@echo "All labs cleaned."
