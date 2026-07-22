#!/usr/bin/env bash
# Lab 8 demo — RustFS as an S3 data lake: DuckDB writes and queries Parquet in place.
set -euo pipefail

COMPOSE="docker compose"
mc()  { $COMPOSE exec -T mc mc "$@"; }
say() { printf '\n\033[1;34m# %s\033[0m\n' "$*"; }
# Run SQL in DuckDB with the RustFS S3 endpoint preconfigured.
S3SET="LOAD httpfs; SET s3_endpoint='rustfs:9000'; SET s3_url_style='path'; SET s3_use_ssl=false; SET s3_access_key_id='rustfsadmin'; SET s3_secret_access_key='rustfsadmin'; SET s3_region='us-east-1';"
ddb() { $COMPOSE exec -T duckdb duckdb -c "$S3SET $1"; }

mc mb --ignore-existing rfs/lake >/dev/null 2>&1

say "There is no database server here — just Parquet FILES in a bucket, and a query"
say "engine (DuckDB) that reads them over S3. First, WRITE a dataset to the lake:"
ddb "COPY (SELECT i AS id, (i*37)%100 AS score, 'row'||i AS label FROM range(5000) t(i))
       TO 's3://lake/events.parquet' (FORMAT PARQUET);
     SELECT 'wrote 5000 rows to s3://lake/events.parquet' AS status;"

say "It is a real object in RustFS — mc sees it, erasure-coded like any other object:"
mc ls rfs/lake
mc stat rfs/lake/events.parquet | sed -n '1,4p'

say "Now QUERY it in place, straight from S3 — no load step, no copy:"
ddb "SELECT count(*) AS rows, round(avg(score),2) AS avg_score, count(DISTINCT score) AS distinct_scores
       FROM read_parquet('s3://lake/events.parquet');"

say "Real analytics: filter + aggregate pushed down to the Parquet scan:"
ddb "SELECT score, count(*) AS n
       FROM read_parquet('s3://lake/events.parquet')
       WHERE score >= 90 GROUP BY score ORDER BY score LIMIT 5;"

say "The ETL loop closes here: transform and WRITE a derived table back to the lake:"
ddb "COPY (SELECT score, count(*) AS n
            FROM read_parquet('s3://lake/events.parquet') GROUP BY score ORDER BY score)
       TO 's3://lake/score_histogram.parquet' (FORMAT PARQUET);
     SELECT 'wrote s3://lake/score_histogram.parquet' AS status;"
mc ls rfs/lake

mc rm --recursive --force rfs/lake >/dev/null 2>&1 || true
mc rb --force rfs/lake >/dev/null 2>&1 || true
printf '\n\033[1;32mDemo complete.\033[0m RustFS is the storage; DuckDB is the compute. That is a data lake.\n'
