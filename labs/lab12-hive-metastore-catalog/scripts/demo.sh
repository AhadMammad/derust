#!/usr/bin/env bash
# Lab 12 demo — run the Hive-catalog PySpark job, then show the tables' data on RustFS.
set -euo pipefail
COMPOSE="docker compose"

# Plain Hive/Parquet tables — no table-format jars needed.
$COMPOSE exec -T spark bash -c 'spark-submit --master "local[2]" /home/jobs/demo.py'

printf '\n\033[1;34m# On RustFS: the managed table under the warehouse, and the external table at its own path\033[0m\n'
$COMPOSE exec -T mc mc ls --recursive rfs/warehouse | grep -E 'analytics.db/sales|external/events' | head -n 20

printf '\n\033[1;32mExplore it live:\033[0m JupyterLab http://localhost:8888/?token=derust  ·  RustFS console http://localhost:9001\n'
