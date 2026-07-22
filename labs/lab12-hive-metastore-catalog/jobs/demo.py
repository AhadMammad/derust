#!/usr/bin/env python3
"""Lab 12 demo — the Hive Metastore as the lakehouse catalog: schema + location in the
metastore, data on RustFS. Plain Spark/Hive tables (no table format needed)."""
from pyspark.sql import SparkSession


def say(msg):
    print("\n\033[1;34m# %s\033[0m" % msg, flush=True)


# catalogImplementation=hive + metastore URI + s3a warehouse are baked into spark-defaults.
spark = SparkSession.builder.appName("lab12-hive-demo").getOrCreate()
spark.sparkContext.setLogLevel("WARN")
EXT_PATH = "s3a://warehouse/external/events"

say("Create a database and a MANAGED Parquet table (the warehouse owns the files):")
spark.sql("CREATE DATABASE IF NOT EXISTS analytics")
spark.sql("DROP TABLE IF EXISTS analytics.sales")
spark.sql("CREATE TABLE analytics.sales (id INT, region STRING, amount DOUBLE) USING parquet")
spark.sql("INSERT INTO analytics.sales VALUES (1,'emea',100.0),(2,'amer',250.0),(3,'apac',175.0)")
spark.table("analytics.sales").orderBy("id").show()

say("Create an EXTERNAL table over Parquet we place at a chosen RustFS location:")
spark.createDataFrame([(1, "a"), (2, "b"), (3, "c"), (4, "d")], "id INT, label STRING") \
    .write.mode("overwrite").parquet(EXT_PATH)
spark.sql("DROP TABLE IF EXISTS analytics.events_ext")
spark.sql("CREATE TABLE analytics.events_ext (id INT, label STRING) USING parquet LOCATION '%s'" % EXT_PATH)
spark.table("analytics.events_ext").orderBy("id").show()

say("One catalog, both tables — SHOW TABLES lists them regardless of where the data lives:")
spark.sql("SHOW TABLES IN analytics").show(truncate=False)

say("The catalog stores schema + LOCATION + table type. DESCRIBE FORMATTED proves it:")
spark.sql("DESCRIBE FORMATTED analytics.events_ext") \
    .where("col_name in ('Location', 'Type', 'Provider')").show(truncate=False)

say("Look INSIDE the catalog: query the metastore's OWN Postgres database directly.")
say("Metadata (names, types, s3a locations) lives in Postgres; the bytes live in RustFS:")
q = ('(SELECT t."TBL_NAME" AS name, t."TBL_TYPE" AS type, s."LOCATION" AS location '
     'FROM "TBLS" t JOIN "SDS" s ON t."SD_ID" = s."SD_ID" '
     'WHERE t."TBL_NAME" IN (\'sales\', \'events_ext\')) q')
(spark.read.format("jdbc")
    .option("url", "jdbc:postgresql://postgres:5432/metastore")
    .option("dbtable", q).option("user", "hive").option("password", "hivepw")
    .option("driver", "org.postgresql.Driver").load().show(truncate=False))

say("Managed vs external on DROP: dropping the EXTERNAL table removes only the catalog entry —")
say("its data stays on RustFS (that's what 'external' means):")
spark.sql("DROP TABLE analytics.events_ext")
still_there = spark.read.parquet(EXT_PATH).count()
print("rows still readable at %s after DROP: %d" % (EXT_PATH, still_there), flush=True)

print("\n\033[1;32mDemo complete.\033[0m The Hive Metastore is the catalog; RustFS holds the data.", flush=True)
spark.stop()
