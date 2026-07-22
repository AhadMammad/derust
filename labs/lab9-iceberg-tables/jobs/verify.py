#!/usr/bin/env python3
"""Lab 9 verification — Iceberg table on RustFS via the Hive catalog. PASS/FAIL, exit 1 on failure."""
import sys
from pyspark.sql import SparkSession

def pass_(m): print("\033[1;32mPASS:\033[0m %s" % m, flush=True)
def fail(m):
    print("\033[1;31mFAIL:\033[0m %s" % m, file=sys.stderr, flush=True)
    sys.exit(1)

spark = (
    SparkSession.builder.appName("lab9-iceberg-verify")
    .config("spark.sql.extensions", "org.apache.iceberg.spark.extensions.IcebergSparkSessionExtensions")
    .config("spark.sql.catalog.lake", "org.apache.iceberg.spark.SparkCatalog")
    .config("spark.sql.catalog.lake.type", "hive")
    .config("spark.sql.catalog.lake.uri", "thrift://hive-metastore:9083")
    .config("spark.sql.catalog.lake.warehouse", "s3a://warehouse/iceberg")
    .getOrCreate()
)
spark.sparkContext.setLogLevel("ERROR")
print("==> Lab 9 checks", flush=True)

# Fresh table.
spark.sql("CREATE DATABASE IF NOT EXISTS lake.db")
spark.sql("DROP TABLE IF EXISTS lake.db.events")
spark.sql("CREATE TABLE lake.db.events (id BIGINT, score INT, label STRING) USING iceberg")

# 1) The table is registered in the Hive Metastore (visible via SHOW TABLES).
tables = [r.tableName for r in spark.sql("SHOW TABLES IN lake.db").collect()]
if "events" not in tables:
    fail("table 'events' not registered in the Hive catalog")
pass_("Iceberg table registered in the Hive Metastore catalog")

# 2) Insert -> exact row count.
spark.sql("INSERT INTO lake.db.events VALUES (1,10,'a'),(2,20,'b'),(3,30,'c'),(4,40,'d')")
n = spark.table("lake.db.events").count()
if n != 4:
    fail("expected 4 rows after insert, got %d" % n)
pass_("insert produced the exact row count (4)")

# 3) ACID UPDATE + DELETE change rows in place.
spark.sql("UPDATE lake.db.events SET score = 99 WHERE id = 1")
spark.sql("DELETE FROM lake.db.events WHERE id = 4")
n99 = spark.sql("SELECT count(*) c FROM lake.db.events WHERE score = 99").first().c
ntot = spark.table("lake.db.events").count()
if n99 != 1 or ntot != 3:
    fail("UPDATE/DELETE wrong: score99=%d total=%d (expected 1 and 3)" % (n99, ntot))
pass_("row-level UPDATE and DELETE applied (3 rows, one updated)")

# 4) Snapshots exist and time travel returns the pre-update state.
snaps = spark.sql("SELECT snapshot_id FROM lake.db.events.snapshots ORDER BY committed_at").collect()
if len(snaps) < 3:
    fail("expected >=3 snapshots (insert, update, delete), got %d" % len(snaps))
first = snaps[0][0]
tt = spark.sql("SELECT count(*) c FROM lake.db.events VERSION AS OF %d WHERE score = 99" % first).first().c
if tt != 0:
    fail("time travel to first snapshot should predate the update (score99=%d, expected 0)" % tt)
pass_("time travel to the first snapshot returns the original data")

# 5) Schema evolution adds a column without rewriting existing rows.
spark.sql("ALTER TABLE lake.db.events ADD COLUMN category STRING")
cols = [f.name for f in spark.table("lake.db.events").schema.fields]
if "category" not in cols:
    fail("ADD COLUMN did not take effect")
old = spark.sql("SELECT category FROM lake.db.events WHERE id = 2").first().category
if old is not None:
    fail("pre-existing row should read NULL for the new column, got %r" % old)
pass_("schema evolution added a column (old rows read NULL)")

print("\n\033[1;32mLab 9 PASS\033[0m — Iceberg tables on RustFS: ACID, snapshots, time travel, schema evolution.", flush=True)
spark.stop()
