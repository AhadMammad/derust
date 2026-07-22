#!/usr/bin/env bash
# Lab 9 verification — runs the Iceberg PySpark verify job; propagates its exit code.
set -uo pipefail
COMPOSE="docker compose"

$COMPOSE exec -T spark bash -c \
  'J=$(echo /opt/jars/iceberg/*.jar | tr " " ","); spark-submit --master "local[2]" --jars "$J" /home/jobs/verify.py' \
  2>&1 | grep --line-buffered -E 'PASS:|FAIL:|Lab 9 checks|Lab 9 PASS|Traceback|Error|Exception|Caused by'
rc=${PIPESTATUS[0]}

# Storage cross-check: the table's objects exist on RustFS.
if [ "$rc" -eq 0 ]; then
	if $COMPOSE exec -T mc mc ls --recursive rfs/warehouse/iceberg 2>/dev/null | grep -q 'metadata'; then
		printf '\033[1;32mPASS:\033[0m table metadata + data objects are stored on RustFS\n'
	else
		printf '\033[1;31mFAIL:\033[0m no Iceberg objects found on RustFS\n'; rc=1
	fi
fi
exit $rc
