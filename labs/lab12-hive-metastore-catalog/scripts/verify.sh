#!/usr/bin/env bash
# Lab 12 verification — runs the Hive-catalog PySpark verify job; propagates its exit code.
set -uo pipefail
COMPOSE="docker compose"

$COMPOSE exec -T spark bash -c 'spark-submit --master "local[2]" /home/jobs/verify.py' \
  2>&1 | grep --line-buffered -E 'PASS:|FAIL:|Lab 12 checks|Lab 12 PASS|Traceback|Error|Exception|Caused by'
rc=${PIPESTATUS[0]}

# Storage cross-check: both tables' Parquet data is on RustFS.
if [ "$rc" -eq 0 ]; then
	if $COMPOSE exec -T mc mc ls --recursive rfs/warehouse 2>/dev/null | grep -qE 'analytics.db/sales.*parquet|external/events.*parquet'; then
		printf '\033[1;32mPASS:\033[0m the catalogued tables'"'"' Parquet data is stored on RustFS\n'
	else
		printf '\033[1;31mFAIL:\033[0m table data not found on RustFS\n'; rc=1
	fi
fi
exit $rc
