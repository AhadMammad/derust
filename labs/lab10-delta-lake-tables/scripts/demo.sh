#!/usr/bin/env bash
# Lab 10 demo — run the Delta PySpark job, then show the table files that landed on RustFS.
set -euo pipefail
COMPOSE="docker compose"

$COMPOSE exec -T spark bash -c \
  'J=$(echo /opt/jars/delta/*.jar | tr " " ","); spark-submit --master "local[2]" --jars "$J" /home/jobs/demo.py'

printf '\n\033[1;34m# On RustFS, the Delta table is Parquet data files + a _delta_log/ transaction log\033[0m\n'
$COMPOSE exec -T mc mc ls --recursive rfs/warehouse | grep -E 'lakehouse.db/events' | head -n 20

printf '\n\033[1;32mExplore it live:\033[0m JupyterLab http://localhost:8888/?token=derust  ·  RustFS console http://localhost:9001\n'
