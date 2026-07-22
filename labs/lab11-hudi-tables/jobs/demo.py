#!/usr/bin/env python3
"""Lab 11 demo — create an Apache Hudi table on RustFS, catalogued in Hive; upserts + incremental query."""
from pyspark.sql import SparkSession


def say(msg):
    print("\n\033[1;34m# %s\033[0m" % msg, flush=True)


# Hudi needs Kryo + its session extension + catalog. Tables register in the Hive
# Metastore (catalogImplementation=hive, baked in); data lands on RustFS.
spark = (
    SparkSession.builder.appName("lab11-hudi-demo")
    .config("spark.serializer", "org.apache.spark.serializer.KryoSerializer")
    .config("spark.sql.extensions", "org.apache.spark.sql.hudi.HoodieSparkSessionExtension")
    .config("spark.sql.catalog.spark_catalog", "org.apache.spark.sql.hudi.catalog.HoodieCatalog")
    # Keep it simple on object storage: no Hudi metadata table (avoids extra S3 writes).
    .config("hoodie.metadata.enable", "false")
    .getOrCreate()
)
spark.sparkContext.setLogLevel("WARN")
# Managed table: its files live under the warehouse and DROP TABLE deletes them, so
# re-running the lab starts clean.
PATH = "s3a://warehouse/lakehouse.db/events"

say("Create a Hudi (Copy-on-Write) table with a primary key, registered in Hive:")
spark.sql("CREATE DATABASE IF NOT EXISTS lakehouse")
spark.sql("DROP TABLE IF EXISTS lakehouse.events")
spark.sql(
    "CREATE TABLE lakehouse.events (id BIGINT, score INT, label STRING) "
    "USING hudi TBLPROPERTIES (type = 'cow', primaryKey = 'id')"
)

say("Initial load of 4 records (this is the first commit on the timeline):")
spark.sql("INSERT INTO lakehouse.events VALUES (1,10,'a'),(2,20,'b'),(3,30,'c'),(4,40,'d')")
spark.table("lakehouse.events").orderBy("id").show()
first_commit = spark.sql("SELECT min(_hoodie_commit_time) t FROM lakehouse.events").first().t
print("first commit instant: %s" % first_commit, flush=True)

say("UPSERT via MERGE — update id=2's score and insert a new id=5 (Hudi dedupes on the key):")
spark.sql("""
    MERGE INTO lakehouse.events t
    USING (SELECT * FROM VALUES (CAST(2 AS BIGINT), 222, 'b2'), (CAST(5 AS BIGINT), 50, 'e') AS s(id, score, label)) s
    ON t.id = s.id
    WHEN MATCHED THEN UPDATE SET score = s.score, label = s.label
    WHEN NOT MATCHED THEN INSERT *
""")
say("id=2 was updated in place (not duplicated) and id=5 added — 5 rows total:")
spark.table("lakehouse.events").orderBy("id").show()

say("INCREMENTAL QUERY — read only the records written by the latest (upsert) commit:")
latest_commit = spark.sql("SELECT max(_hoodie_commit_time) t FROM lakehouse.events").first().t
print("(first load committed at %s; reading incrementally from the upsert commit %s)" % (first_commit, latest_commit), flush=True)
incr = (
    spark.read.format("hudi")
    .option("hoodie.datasource.query.type", "incremental")
    .option("hoodie.datasource.read.begin.instanttime", latest_commit)
    .load(PATH)
)
incr.select("_hoodie_commit_time", "id", "score", "label").orderBy("id").show(truncate=False)

say("The Hudi timeline lives in the .hoodie/ directory on RustFS:")
print("(see 'mc ls' output below)", flush=True)

print("\n\033[1;32mDemo complete.\033[0m Hudi table in the Hive catalog; .hoodie timeline + Parquet on RustFS.", flush=True)
spark.stop()
