#!/usr/bin/env python3
"""Lab 10 demo — create a Delta Lake table on RustFS, catalogued in Hive; ACID + MERGE + time travel."""
from pyspark.sql import SparkSession


def say(msg):
    print("\n\033[1;34m# %s\033[0m" % msg, flush=True)


# Delta uses the built-in 'spark_catalog' (Hive) — tables register in the Metastore,
# data lands on RustFS (spark.sql.warehouse.dir = s3a://warehouse/, baked in).
spark = (
    SparkSession.builder.appName("lab10-delta-demo")
    .config("spark.sql.extensions", "io.delta.sql.DeltaSparkSessionExtension")
    .config("spark.sql.catalog.spark_catalog", "org.apache.spark.sql.delta.catalog.DeltaCatalog")
    .getOrCreate()
)
spark.sparkContext.setLogLevel("WARN")

say("Create a Delta table registered in the Hive Metastore:")
spark.sql("CREATE DATABASE IF NOT EXISTS lakehouse")
spark.sql("DROP TABLE IF EXISTS lakehouse.events")
spark.sql("CREATE TABLE lakehouse.events (id BIGINT, score INT, label STRING) USING delta")
spark.sql("INSERT INTO lakehouse.events VALUES (1,10,'a'),(2,20,'b'),(3,30,'c'),(4,40,'d')")
load_version = spark.sql("DESCRIBE HISTORY lakehouse.events").agg({"version": "max"}).first()[0]
spark.table("lakehouse.events").orderBy("id").show()

say("ACID UPDATE + DELETE on immutable object storage:")
spark.sql("UPDATE lakehouse.events SET score = 99 WHERE id = 1")
spark.sql("DELETE FROM lakehouse.events WHERE id = 4")
spark.table("lakehouse.events").orderBy("id").show()

say("MERGE (upsert): update id=2's score, insert a new id=5 in one atomic statement:")
spark.sql("""
    MERGE INTO lakehouse.events t
    USING (SELECT * FROM VALUES (2, 222, 'b2'), (5, 50, 'e') AS s(id, score, label)) s
    ON t.id = s.id
    WHEN MATCHED THEN UPDATE SET score = s.score, label = s.label
    WHEN NOT MATCHED THEN INSERT *
""")
spark.table("lakehouse.events").orderBy("id").show()

say("DESCRIBE HISTORY — the Delta transaction log (one version per commit):")
spark.sql("DESCRIBE HISTORY lakehouse.events").select("version", "operation").orderBy("version").show(truncate=False)

say("TIME TRAVEL — read the table as of the initial load (version %d):" % load_version)
spark.sql("SELECT * FROM lakehouse.events VERSION AS OF %d ORDER BY id" % load_version).show()

print("\n\033[1;32mDemo complete.\033[0m Delta table in the Hive catalog; _delta_log + Parquet on RustFS.", flush=True)
spark.stop()
