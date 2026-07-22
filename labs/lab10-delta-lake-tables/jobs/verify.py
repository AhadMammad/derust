#!/usr/bin/env python3
"""Lab 10 verification — Delta Lake table on RustFS via the Hive catalog. PASS/FAIL, exit 1 on failure."""
import sys
from pyspark.sql import SparkSession

def pass_(m): print("\033[1;32mPASS:\033[0m %s" % m, flush=True)
def fail(m):
    print("\033[1;31mFAIL:\033[0m %s" % m, file=sys.stderr, flush=True)
    sys.exit(1)

spark = (
    SparkSession.builder.appName("lab10-delta-verify")
    .config("spark.sql.extensions", "io.delta.sql.DeltaSparkSessionExtension")
    .config("spark.sql.catalog.spark_catalog", "org.apache.spark.sql.delta.catalog.DeltaCatalog")
    .getOrCreate()
)
spark.sparkContext.setLogLevel("ERROR")
print("==> Lab 10 checks", flush=True)

spark.sql("CREATE DATABASE IF NOT EXISTS lakehouse")
spark.sql("DROP TABLE IF EXISTS lakehouse.events")
spark.sql("CREATE TABLE lakehouse.events (id BIGINT, score INT, label STRING) USING delta")

# 1) Registered in the Hive Metastore as a Delta table.
tables = [r.tableName for r in spark.sql("SHOW TABLES IN lakehouse").collect()]
if "events" not in tables:
    fail("table 'events' not registered in the Hive catalog")
provider = spark.sql("DESCRIBE TABLE EXTENDED lakehouse.events") \
    .where("col_name = 'Provider'").select("data_type").first()
if not provider or provider[0].lower() != "delta":
    fail("table provider is not 'delta' (got %r)" % (provider,))
pass_("Delta table registered in the Hive Metastore (provider=delta)")

# 2) Insert -> exact count; capture the load version for time travel.
spark.sql("INSERT INTO lakehouse.events VALUES (1,10,'a'),(2,20,'b'),(3,30,'c'),(4,40,'d')")
load_version = spark.sql("DESCRIBE HISTORY lakehouse.events").agg({"version": "max"}).first()[0]
if spark.table("lakehouse.events").count() != 4:
    fail("expected 4 rows after insert")
pass_("insert produced the exact row count (4)")

# 3) UPDATE + DELETE.
spark.sql("UPDATE lakehouse.events SET score = 99 WHERE id = 1")
spark.sql("DELETE FROM lakehouse.events WHERE id = 4")
if spark.table("lakehouse.events").count() != 3 or \
   spark.sql("SELECT count(*) c FROM lakehouse.events WHERE score = 99").first().c != 1:
    fail("UPDATE/DELETE result unexpected")
pass_("row-level UPDATE and DELETE applied (3 rows, one updated)")

# 4) MERGE upsert: id=2 updated, id=5 inserted.
spark.sql("""
    MERGE INTO lakehouse.events t
    USING (SELECT * FROM VALUES (2, 222, 'b2'), (5, 50, 'e') AS s(id, score, label)) s
    ON t.id = s.id
    WHEN MATCHED THEN UPDATE SET score = s.score, label = s.label
    WHEN NOT MATCHED THEN INSERT *
""")
score2 = spark.sql("SELECT score FROM lakehouse.events WHERE id = 2").first().score
has5 = spark.sql("SELECT count(*) c FROM lakehouse.events WHERE id = 5").first().c
if score2 != 222 or has5 != 1 or spark.table("lakehouse.events").count() != 4:
    fail("MERGE upsert wrong: score2=%s has5=%s total=%d" % (score2, has5, spark.table('lakehouse.events').count()))
pass_("MERGE upserted (id=2 updated, id=5 inserted; 4 rows)")

# 5) The transaction log has a version per commit.
versions = spark.sql("DESCRIBE HISTORY lakehouse.events").count()
if versions < 5:
    fail("expected >=5 Delta versions, got %d" % versions)
pass_("DESCRIBE HISTORY shows a version per commit (%d versions)" % versions)

# 6) Time travel to the initial load returns the original 4 rows, none updated.
tt = spark.sql("SELECT count(*) c FROM lakehouse.events VERSION AS OF %d WHERE score = 99" % load_version).first().c
ttn = spark.sql("SELECT count(*) c FROM lakehouse.events VERSION AS OF %d" % load_version).first().c
if ttn != 4 or tt != 0:
    fail("time travel wrong: rows=%d score99=%d (expected 4 and 0)" % (ttn, tt))
pass_("time travel to the initial load returns the original data")

print("\n\033[1;32mLab 10 PASS\033[0m — Delta Lake on RustFS: ACID, MERGE, transaction log, time travel.", flush=True)
spark.stop()
