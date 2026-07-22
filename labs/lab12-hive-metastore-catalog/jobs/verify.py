#!/usr/bin/env python3
"""Lab 12 verification — the Hive Metastore as the catalog for tables on RustFS. PASS/FAIL."""
import sys
from pyspark.sql import SparkSession

def pass_(m): print("\033[1;32mPASS:\033[0m %s" % m, flush=True)
def fail(m):
    print("\033[1;31mFAIL:\033[0m %s" % m, file=sys.stderr, flush=True)
    sys.exit(1)

spark = SparkSession.builder.appName("lab12-hive-verify").getOrCreate()
spark.sparkContext.setLogLevel("ERROR")
print("==> Lab 12 checks", flush=True)
EXT_PATH = "s3a://warehouse/external/events"

spark.sql("CREATE DATABASE IF NOT EXISTS analytics")
spark.sql("DROP TABLE IF EXISTS analytics.sales")
spark.sql("DROP TABLE IF EXISTS analytics.events_ext")

# Managed table.
spark.sql("CREATE TABLE analytics.sales (id INT, region STRING, amount DOUBLE) USING parquet")
spark.sql("INSERT INTO analytics.sales VALUES (1,'emea',100.0),(2,'amer',250.0),(3,'apac',175.0)")
# External table over a chosen location.
spark.createDataFrame([(1, "a"), (2, "b"), (3, "c"), (4, "d")], "id INT, label STRING") \
    .write.mode("overwrite").parquet(EXT_PATH)
spark.sql("CREATE TABLE analytics.events_ext (id INT, label STRING) USING parquet LOCATION '%s'" % EXT_PATH)

# 1) Both tables catalogued.
names = [r.tableName for r in spark.sql("SHOW TABLES IN analytics").collect()]
if "sales" not in names or "events_ext" not in names:
    fail("expected both tables in the catalog, got %s" % names)
pass_("both tables registered in the Hive Metastore catalog")

# 2) Queries return the expected rows.
if spark.table("analytics.sales").count() != 3 or spark.table("analytics.events_ext").count() != 4:
    fail("row counts wrong (sales!=3 or events_ext!=4)")
pass_("catalogued tables query correctly (sales=3, events_ext=4)")

# 3) The catalog records an s3a:// location and EXTERNAL type for the external table.
desc = {r.col_name: r.data_type for r in spark.sql("DESCRIBE FORMATTED analytics.events_ext").collect()}
loc = desc.get("Location", "")
ttype = desc.get("Type", "")
if not loc.startswith("s3a://") or ttype != "EXTERNAL":
    fail("DESCRIBE FORMATTED wrong: Location=%r Type=%r" % (loc, ttype))
pass_("catalog records the s3a:// location and EXTERNAL type")

# 4) The metastore's own Postgres DB holds the metadata (queried directly via JDBC).
q = ('(SELECT t."TBL_NAME" AS name, s."LOCATION" AS location '
     'FROM "TBLS" t JOIN "SDS" s ON t."SD_ID" = s."SD_ID" '
     'WHERE t."TBL_NAME" = \'events_ext\') q')
rows = (spark.read.format("jdbc")
        .option("url", "jdbc:postgresql://postgres:5432/metastore")
        .option("dbtable", q).option("user", "hive").option("password", "hivepw")
        .option("driver", "org.postgresql.Driver").load().collect())
if not rows or not rows[0].location.startswith("s3a://"):
    fail("metastore Postgres does not hold the table's s3a location (got %r)" % (rows,))
pass_("the metastore's Postgres DB holds the schema + s3a location")

# 5) Dropping the EXTERNAL table leaves its data on RustFS.
spark.sql("DROP TABLE analytics.events_ext")
if spark.read.parquet(EXT_PATH).count() != 4:
    fail("external data was removed on DROP (should persist)")
pass_("dropping the external table keeps its data on RustFS")

print("\n\033[1;32mLab 12 PASS\033[0m — the Hive Metastore catalogs schema + location; RustFS holds the data.", flush=True)
spark.stop()
