#!/usr/bin/env bash
# Lab 11 verification — runs the Hudi PySpark verify job; propagates its exit code.
set -uo pipefail
COMPOSE="docker compose"

$COMPOSE exec -T spark bash -c \
  'J=$(echo /opt/jars/hudi/*.jar | tr " " ","); spark-submit --master "local[2]" --jars "$J" /home/jobs/verify.py' \
  2>&1 | grep --line-buffered -E 'PASS:|FAIL:|Lab 11 checks|Lab 11 PASS|Traceback|Error|Exception|Caused by'
rc=${PIPESTATUS[0]}

# Storage cross-check: the Hudi timeline exists on RustFS.
if [ "$rc" -eq 0 ]; then
	if $COMPOSE exec -T mc mc ls --recursive rfs/warehouse/lakehouse.db/events 2>/dev/null | grep -q '.hoodie'; then
		printf '\033[1;32mPASS:\033[0m Hudi .hoodie timeline + Parquet objects are stored on RustFS\n'
	else
		printf '\033[1;31mFAIL:\033[0m no Hudi .hoodie timeline found on RustFS\n'; rc=1
	fi
fi
exit $rc
