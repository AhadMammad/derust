#!/usr/bin/env bash
# Lab 10 verification — runs the Delta PySpark verify job; propagates its exit code.
set -uo pipefail
COMPOSE="docker compose"

$COMPOSE exec -T spark bash -c \
  'J=$(echo /opt/jars/delta/*.jar | tr " " ","); spark-submit --master "local[2]" --jars "$J" /home/jobs/verify.py' \
  2>&1 | grep --line-buffered -E 'PASS:|FAIL:|Lab 10 checks|Lab 10 PASS|Traceback|Error|Exception|Caused by'
rc=${PIPESTATUS[0]}

# Storage cross-check: the Delta transaction log exists on RustFS.
if [ "$rc" -eq 0 ]; then
	if $COMPOSE exec -T mc mc ls --recursive rfs/warehouse 2>/dev/null | grep -q '_delta_log'; then
		printf '\033[1;32mPASS:\033[0m Delta _delta_log + Parquet objects are stored on RustFS\n'
	else
		printf '\033[1;31mFAIL:\033[0m no Delta _delta_log found on RustFS\n'; rc=1
	fi
fi
exit $rc
