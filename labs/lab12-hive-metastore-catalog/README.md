# Lab 12 — The Hive Metastore Catalog on RustFS

**Goal:** the capstone. See the **catalog** on its own terms — the Hive Metastore as the single source of
truth for a table's **schema and location**, while RustFS holds the **data**. Create managed and
external tables, prove the catalog only stores *pointers*, and look **inside** the metastore's own
Postgres database.

## The idea

Labs 9–11 each put a different table format (Iceberg, Delta, Hudi) into a **Hive Metastore**. This lab
zooms in on that catalog. The metastore is a small database (here, Postgres) that records, for every
table: its **schema**, its **type** (managed vs external), and its **location** — a URI like
`s3a://warehouse/...`. It stores **no data**; the bytes live on RustFS. Any engine that speaks the
metastore (Spark, Trino, Hive, Flink) resolves a table name to that schema + location and reads the
files directly.

- **Managed table** — the warehouse owns the data. `DROP TABLE` deletes both the catalog entry **and**
  the files.
- **External table** — you point the catalog at data you manage (an explicit `LOCATION`). `DROP TABLE`
  removes only the catalog entry; **the data stays** on RustFS.

```
Spark: SELECT * FROM analytics.events_ext
   │  1. ask the catalog: schema? location?
   ▼
Hive Metastore (Postgres)  ── name → schema, type=EXTERNAL, location=s3a://warehouse/external/events
   │  2. read the files directly
   ▼
RustFS  s3a://warehouse/...   (Parquet data — the metastore never sees the bytes)
```

Same five-service stack as Labs 9–11.

## Run it

```bash
make build    # one-time: build the Spark + metastore images (shared across the lakehouse labs)
make up       # start the stack; waits for RustFS, the bucket, and the metastore
make demo     # create managed + external tables, inspect the catalog AND its Postgres DB
make verify   # automated PASS/FAIL checks
make notebook # print the JupyterLab URL for the interactive notebook
make clean    # stop everything and delete volumes
```

> Same heads-up as Lab 9 (heavier stack; the metastore is amd64/emulated on Apple Silicon; `make build`
> needs internet).

## What to look for

- `DESCRIBE FORMATTED analytics.events_ext` shows **`Type = EXTERNAL`** and
  **`Location = s3a://warehouse/external/events`** — the catalog knows *where*, not *what bytes*.
- The demo then queries the metastore's **Postgres** directly (`TBLS` ⨝ `SDS`) and prints
  `sales → MANAGED_TABLE` and `events_ext → EXTERNAL_TABLE`, each with its `s3a://` location. That's the
  catalog's raw truth.
- After `DROP TABLE analytics.events_ext`, the Parquet is **still readable** at its path — dropping an
  external table doesn't touch the data.
- `mc ls --recursive rfs/warehouse` shows the managed table under `analytics.db/sales/` and the external
  one under `external/events/`.

## What `make verify` checks

1. **Both** tables (managed + external) are registered in the catalog.
2. They **query correctly** (sales=3, events_ext=4).
3. `DESCRIBE FORMATTED` records the **`s3a://` location** and **`EXTERNAL`** type.
4. The metastore's **Postgres DB** (queried directly over JDBC) holds the schema + `s3a://` location.
5. **Dropping the external table keeps its data** on RustFS.
