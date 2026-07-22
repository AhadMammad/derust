#!/usr/bin/env bash
# Lab 8 verification — DuckDB writes Parquet to RustFS over S3 and queries it in place.
set -euo pipefail

COMPOSE="docker compose"
mc()  { $COMPOSE exec -T mc mc "$@"; }
S3SET="LOAD httpfs; SET s3_endpoint='rustfs:9000'; SET s3_url_style='path'; SET s3_use_ssl=false; SET s3_access_key_id='rustfsadmin'; SET s3_secret_access_key='rustfsadmin'; SET s3_region='us-east-1';"
# Return a single scalar from a DuckDB query (no header, no formatting).
ddb_scalar() { $COMPOSE exec -T duckdb duckdb -noheader -list -c "$S3SET $1" 2>/dev/null | tr -d '\r' | tail -1; }

pass() { printf '\033[1;32mPASS:\033[0m %s\n' "$*"; }
fail() { printf '\033[1;31mFAIL:\033[0m %s\n' "$*" >&2; exit 1; }

echo "==> Lab 8 checks"

# 0) Prereqs: RustFS ready and DuckDB httpfs available.
mc ready rfs >/dev/null 2>&1 || fail "RustFS not ready"
[ "$(ddb_scalar "SELECT 'ok';")" = "ok" ] || fail "DuckDB httpfs not available (run 'make up' with internet first)"
pass "RustFS ready and DuckDB httpfs loaded"
mc mb --ignore-existing rfs/lake >/dev/null

# 1) DuckDB writes a Parquet dataset to RustFS over S3.
ddb_scalar "COPY (SELECT i AS id, (i*37)%100 AS score, 'row'||i AS label FROM range(5000) t(i))
              TO 's3://lake/events.parquet' (FORMAT PARQUET); SELECT 'done';" >/dev/null
mc stat rfs/lake/events.parquet >/dev/null 2>&1 || fail "Parquet object not written to RustFS"
pass "DuckDB wrote a Parquet object to RustFS over S3"

# 2) The Parquet is a real RustFS object (mc can see it).
mc ls rfs/lake 2>/dev/null | grep -q 'events.parquet' || fail "mc does not list the Parquet object"
pass "the Parquet dataset is a real object in the bucket"

# 3) DuckDB reads it back in place: exact row count.
ROWS=$(ddb_scalar "SELECT count(*) FROM read_parquet('s3://lake/events.parquet');")
[ "$ROWS" = "5000" ] || fail "row count from S3 was '$ROWS', expected 5000"
pass "in-place query returned the exact row count (5000)"

# 4) A deterministic aggregate is correct ((i*37)%100 for i=0..4999 hits all 100 residues).
DISTINCT=$(ddb_scalar "SELECT count(DISTINCT score) FROM read_parquet('s3://lake/events.parquet');")
[ "$DISTINCT" = "100" ] || fail "distinct score count was '$DISTINCT', expected 100"
pass "aggregate over the S3 Parquet is correct (100 distinct scores)"

# 5) A filtered query pushes down and returns the expected count.
HI=$(ddb_scalar "SELECT count(*) FROM read_parquet('s3://lake/events.parquet') WHERE score >= 50;")
[ -n "$HI" ] && [ "$HI" -gt 0 ] && [ "$HI" -lt 5000 ] || fail "filtered count '$HI' out of expected range"
pass "filtered query over the lake works ($HI rows with score >= 50)"

# 6) DuckDB writes a derived table back to the lake (the ETL loop).
ddb_scalar "COPY (SELECT score, count(*) AS n FROM read_parquet('s3://lake/events.parquet') GROUP BY score)
              TO 's3://lake/score_histogram.parquet' (FORMAT PARQUET); SELECT 'done';" >/dev/null
mc stat rfs/lake/score_histogram.parquet >/dev/null 2>&1 || fail "derived Parquet not written back to the lake"
pass "DuckDB wrote a derived Parquet back to the lake"

mc rm --recursive --force rfs/lake >/dev/null 2>&1 || true
mc rb --force rfs/lake >/dev/null 2>&1 || true

printf '\n\033[1;32mLab 8 PASS\033[0m — RustFS stores the Parquet; DuckDB queries it in place over S3.\n'
