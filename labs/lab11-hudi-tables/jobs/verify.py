#!/usr/bin/env python3
"""Lab 11 verification — Hudi table on RustFS via the Hive catalog. PASS/FAIL, exit 1 on failure."""
import sys
from pyspark.sql import SparkSession

def pass_(m): print("\033[1;32mPASS:\033[0m %s" % m, flush=True)
def fail(m):
    print("\033[1;31mFAIL:\033[0m %s" % m, file=sys.stderr, flush=True)
    sys.exit(1)

spark = (
    SparkSession.builder.appName("lab11-hudi-verify")
    .config("spark.serializer", "org.apache.spark.serializer.KryoSerializer")
    .config("spark.sql.extensions", "org.apache.spark.sql.hudi.HoodieSparkSessionExtension")
    .config("spark.sql.catalog.spark_catalog", "org.apache.spark.sql.hudi.catalog.HoodieCatalog")
    .config("hoodie.metadata.enable", "false")
    .getOrCreate()
)
spark.sparkContext.setLogLevel("ERROR")
print("==> Lab 11 checks", flush=True)
PATH = "s3a://warehouse/lakehouse.db/events"

spark.sql("CREATE DATABASE IF NOT EXISTS lakehouse")
spark.sql("DROP TABLE IF EXISTS lakehouse.events")
spark.sql("CREATE TABLE lakehouse.events (id BIGINT, score INT, label STRING) "
          "USING hudi TBLPROPERTIES (type='cow', primaryKey='id')")

# 1) Registered in the Hive Metastore.
if "events" not in [r.tableName for r in spark.sql("SHOW TABLES IN lakehouse").collect()]:
    fail("table 'events' not registered in the Hive catalog")
pass_("Hudi table registered in the Hive Metastore catalog")

# 2) Initial load -> exact count; capture the first commit instant.
spark.sql("INSERT INTO lakehouse.events VALUES (1,10,'a'),(2,20,'b'),(3,30,'c'),(4,40,'d')")
if spark.table("lakehouse.events").count() != 4:
    fail("expected 4 rows after initial load")
first_commit = spark.sql("SELECT min(_hoodie_commit_time) t FROM lakehouse.events").first().t
pass_("initial load produced the exact row count (4)")

# 3) Upsert (MERGE): id=2 updated in place, id=5 inserted -> 5 rows (no duplicate key).
spark.sql("""
    MERGE INTO lakehouse.events t
    USING (SELECT * FROM VALUES (CAST(2 AS BIGINT), 222, 'b2'), (CAST(5 AS BIGINT), 50, 'e') AS s(id, score, label)) s
    ON t.id = s.id
    WHEN MATCHED THEN UPDATE SET score = s.score, label = s.label
    WHEN NOT MATCHED THEN INSERT *
""")
total = spark.table("lakehouse.events").count()
score2 = spark.sql("SELECT score FROM lakehouse.events WHERE id = 2").first().score
dup2 = spark.sql("SELECT count(*) c FROM lakehouse.events WHERE id = 2").first().c
if total != 5 or score2 != 222 or dup2 != 1:
    fail("upsert wrong: total=%d score2=%s dup2=%d (expected 5, 222, 1)" % (total, score2, dup2))
pass_("upsert updated id=2 in place and inserted id=5 (5 rows, key not duplicated)")

# 4) Incremental query from the latest (upsert) commit returns only those records.
latest_commit = spark.sql("SELECT max(_hoodie_commit_time) t FROM lakehouse.events").first().t
if latest_commit == first_commit:
    fail("upsert did not create a new commit instant")
incr = (spark.read.format("hudi")
        .option("hoodie.datasource.query.type", "incremental")
        .option("hoodie.datasource.read.begin.instanttime", latest_commit)
        .load(PATH))
changed = sorted(r.id for r in incr.select("id").collect())
if changed != [2, 5]:
    fail("incremental query returned %s, expected [2, 5]" % changed)
pass_("incremental query returned only the records from the latest commit (id 2 and 5)")

print("\n\033[1;32mLab 11 PASS\033[0m — Apache Hudi on RustFS: primary-key upserts, incremental queries, Hive catalog.", flush=True)
spark.stop()
