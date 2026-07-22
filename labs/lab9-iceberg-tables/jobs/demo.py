#!/usr/bin/env python3
"""Lab 9 demo — create and evolve an Apache Iceberg table on RustFS, catalogued in Hive.

Run headless via spark-submit (see scripts/demo.sh). The same steps are in the notebook.
"""
from pyspark.sql import SparkSession


def say(msg):
    print("\n\033[1;34m# %s\033[0m" % msg, flush=True)


# The Iceberg catalog 'lake' is backed by the Hive Metastore; its files live on RustFS.
# (S3A endpoint, credentials and the metastore URI are baked into spark-defaults.conf.)
spark = (
    SparkSession.builder.appName("lab9-iceberg-demo")
    .config("spark.sql.extensions", "org.apache.iceberg.spark.extensions.IcebergSparkSessionExtensions")
    .config("spark.sql.catalog.lake", "org.apache.iceberg.spark.SparkCatalog")
    .config("spark.sql.catalog.lake.type", "hive")
    .config("spark.sql.catalog.lake.uri", "thrift://hive-metastore:9083")
    .config("spark.sql.catalog.lake.warehouse", "s3a://warehouse/iceberg")
    .getOrCreate()
)
spark.sparkContext.setLogLevel("WARN")

say("Create a database and an Iceberg table in the 'lake' (Hive) catalog:")
spark.sql("CREATE DATABASE IF NOT EXISTS lake.db")
spark.sql("DROP TABLE IF EXISTS lake.db.events")
spark.sql(
    "CREATE TABLE lake.db.events (id BIGINT, score INT, label STRING) "
    "USING iceberg PARTITIONED BY (bucket(4, id))"
)
spark.sql("DESCRIBE TABLE lake.db.events").show(truncate=False)

say("Insert rows (this is a committed snapshot):")
spark.sql("INSERT INTO lake.db.events VALUES (1,10,'a'),(2,20,'b'),(3,30,'c'),(4,40,'d')")
spark.table("lake.db.events").orderBy("id").show()

say("ACID UPDATE and DELETE — row-level, on immutable object storage:")
spark.sql("UPDATE lake.db.events SET score = 99 WHERE id = 1")
spark.sql("DELETE FROM lake.db.events WHERE id = 4")
spark.table("lake.db.events").orderBy("id").show()

say("Every write is a snapshot. Here is the table's history:")
spark.sql("SELECT snapshot_id, committed_at, operation FROM lake.db.events.snapshots ORDER BY committed_at").show(truncate=False)

say("TIME TRAVEL — read the table as of its FIRST snapshot (before the update/delete):")
first = spark.sql("SELECT snapshot_id FROM lake.db.events.snapshots ORDER BY committed_at").first()[0]
spark.sql("SELECT * FROM lake.db.events VERSION AS OF %d ORDER BY id" % first).show()

say("SCHEMA EVOLUTION — add a column with no table rewrite:")
spark.sql("ALTER TABLE lake.db.events ADD COLUMN category STRING")
spark.sql("INSERT INTO lake.db.events VALUES (5,50,'e','new-col')")
spark.table("lake.db.events").orderBy("id").show()

print("\n\033[1;32mDemo complete.\033[0m The table is in the Hive catalog; its data + metadata are on RustFS.", flush=True)
spark.stop()
