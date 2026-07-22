#!/usr/bin/env bash
# Lab 9 demo — run the Iceberg PySpark job, then show the table files that landed on RustFS.
set -euo pipefail
COMPOSE="docker compose"

# Iceberg jars live in their own dir in the image; pass only those to spark-submit.
$COMPOSE exec -T spark bash -c \
  'J=$(echo /opt/jars/iceberg/*.jar | tr " " ","); spark-submit --master "local[2]" --jars "$J" /home/jobs/demo.py'

printf '\n\033[1;34m# On RustFS, the Iceberg table is just objects: a metadata/ tree and a data/ tree\033[0m\n'
$COMPOSE exec -T mc mc ls --recursive rfs/warehouse/iceberg | head -n 20

printf '\n\033[1;32mExplore it live:\033[0m JupyterLab http://localhost:8888/?token=derust  ·  RustFS console http://localhost:9001\n'
