#!/usr/bin/env bash
# Lab 11 demo — run the Hudi PySpark job, then show the table files that landed on RustFS.
set -euo pipefail
COMPOSE="docker compose"

$COMPOSE exec -T spark bash -c \
  'J=$(echo /opt/jars/hudi/*.jar | tr " " ","); spark-submit --master "local[2]" --jars "$J" /home/jobs/demo.py'

printf '\n\033[1;34m# On RustFS, the Hudi table is Parquet data + a .hoodie/ timeline of commits\033[0m\n'
$COMPOSE exec -T mc mc ls --recursive rfs/warehouse/lakehouse.db/events | grep -E '\.hoodie|\.parquet' | head -n 20

printf '\n\033[1;32mExplore it live:\033[0m JupyterLab http://localhost:8888/?token=derust  ·  RustFS console http://localhost:9001\n'
