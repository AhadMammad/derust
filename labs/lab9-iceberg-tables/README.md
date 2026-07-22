# Lab 9 — Apache Iceberg Tables on RustFS

**Goal:** build the first **lakehouse table format** on top of RustFS. Create an **Apache Iceberg**
table whose data lives as objects on RustFS and whose schema is catalogued in a **Hive Metastore** — then
use the features that make Iceberg more than "Parquet in a bucket": **ACID** updates, **snapshots &
time travel**, and **schema evolution**.

## The idea

Lab 8 showed RustFS holding Parquet files that DuckDB queries. That's a *data lake*. A **lakehouse** adds
a **table format** — a layer of metadata over those Parquet files that gives you database-like guarantees:

- **ACID transactions** — `UPDATE`/`DELETE`/`MERGE` that are atomic, even though the underlying objects
  are immutable. Iceberg writes new data files and a new **snapshot** that points at the current set.
- **Snapshots & time travel** — every commit is a snapshot; you can query the table *as of* any past
  snapshot.
- **Schema evolution** — add/rename/drop columns with no table rewrite.
- **A catalog** — the **Hive Metastore** records each table's schema and its location. Any engine that
  speaks the catalog (Spark, Trino, Flink) sees the same tables.

```
Spark (SQL/DataFrame)
   │   creates & queries tables
   ▼
Hive Metastore  ── schema + table location ──►  (Postgres holds the metadata)
   │
   ▼   data + metadata files
RustFS  s3a://warehouse/iceberg/db.db/events/{data,metadata}/…
```

This lab runs five containers: **rustfs** (storage), **mc** (client), **postgres** (metastore DB),
**hive-metastore** (the catalog), and **spark** (Spark 3.5 + JupyterLab with the Iceberg + S3A jars
baked in).

## Run it

```bash
make build    # one-time: build the Spark + metastore images (needs internet)
make up       # start the 5-service stack; waits for RustFS, the bucket, and the metastore
make demo     # headless spark-submit: create/evolve an Iceberg table, then show its objects on RustFS
make verify   # automated PASS/FAIL checks
make notebook # print the JupyterLab URL for the interactive notebook
make ui       # print both UIs (Jupyter + RustFS console)
make clean    # stop everything and delete volumes
```

> **Heads-up:** this stack is heavier than labs 1–8 (Spark + a Hive Metastore + Postgres). The metastore
> image (`apache/hive:3.1.3`) is amd64, so on Apple Silicon it runs under emulation — `make up` takes a
> minute or two. The one-time `make build` needs internet to fetch the connector jars.

## What to look for

- Open **JupyterLab** (`make notebook`) and run `iceberg-on-rustfs.ipynb` cell by cell — the same steps
  as the demo, interactively.
- `mc ls --recursive rfs/warehouse/iceberg` shows the Iceberg layout: a **`data/`** tree of Parquet
  files (partitioned by `bucket(4, id)`) and a **`metadata/`** tree of `*.metadata.json` + Avro manifests
  + `snap-*.avro` snapshot files. The catalog only stores a *pointer* to the current metadata; the table
  state lives on RustFS.
- After the `UPDATE`/`DELETE`, `SELECT * FROM lake.db.events.snapshots` lists a snapshot per commit
  (`append`, `overwrite`, `delete`), and `VERSION AS OF <first-snapshot>` returns the original 4 rows.

## What `make verify` checks

1. The Iceberg table is **registered in the Hive Metastore** (`SHOW TABLES`).
2. `INSERT` yields the **exact row count** (4).
3. Row-level **`UPDATE` + `DELETE`** apply (3 rows remain, one updated).
4. **Time travel** to the first snapshot returns the pre-update data.
5. **Schema evolution** adds a column and pre-existing rows read `NULL` for it.
6. The table's **data + metadata objects** are present on RustFS.
