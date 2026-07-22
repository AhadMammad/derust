# Lab 11 — Apache Hudi Tables on RustFS

**Goal:** build an **Apache Hudi** table on RustFS, catalogued in the Hive Metastore, and use Hudi's
signature features: **primary-key upserts** (deduplicating on the record key) and **incremental
queries** (read only what changed since a commit).

## The idea

Hudi is the third **open table format** (alongside Iceberg and Delta). It was designed around
**mutable, incrementally-processed** data — its defining ideas are:

- **A primary key + upserts.** Every record has a key; writing a record whose key already exists
  **updates it in place** rather than appending a duplicate. This makes Hudi a natural sink for
  change-data-capture and streaming upserts.
- **A commit timeline.** Every write is an instant on a timeline stored in the table's **`.hoodie/`**
  directory.
- **Incremental queries.** Ask "give me only the records written since instant *T*" — the basis of
  efficient incremental ETL, instead of rescanning the whole table.

This lab uses a **Copy-on-Write** (COW) table via Spark SQL. Hudi's **`HoodieCatalog`** registers it in
the **Hive Metastore**; the files (Parquet data + the `.hoodie/` timeline) live on RustFS.

```
Spark ── INSERT / MERGE (upsert by key) ──►  Parquet + .hoodie/<instant>.commit timeline
Hive Metastore ── table schema + location ─────────────────────────────────►  on RustFS
Incremental query: "changes since <instant>"  ──►  only the rows from later commits
```

Same five-service stack as Labs 9–10 (rustfs, mc, postgres, hive-metastore, spark).

## Run it

```bash
make build    # one-time: build the Spark + metastore images (shared across the lakehouse labs)
make up       # start the stack; waits for RustFS, the bucket, and the metastore
make demo     # headless spark-submit: load, upsert-by-key, incremental query, show the timeline
make verify   # automated PASS/FAIL checks
make notebook # print the JupyterLab URL for the interactive notebook
make clean    # stop everything and delete volumes
```

> Same heads-up as Lab 9 (heavier stack; the metastore is amd64/emulated on Apple Silicon; `make build`
> needs internet). Hudi also prints a couple of harmless `Unable to attach Serviceability Agent`
> warnings — ignore them.

## What to look for

- The **`MERGE`** updates `id=2` **in place** and inserts `id=5` — the final table has **5** rows, not 6:
  Hudi deduplicated on the record key.
- The **incremental query** (from the upsert commit) returns **only `id=2` and `id=5`** — the records
  that commit wrote — not the untouched `id=1,3,4`.
- `mc ls --recursive rfs/warehouse/lakehouse.db/events` shows the **`.hoodie/`** timeline
  (`<instant>.commit`, `hoodie.properties`, …) next to the `*.parquet` data.

## What `make verify` checks

1. The Hudi table is **registered in the Hive Metastore**.
2. The initial load yields the **exact row count** (4).
3. **Upsert** (`MERGE`) updates `id=2` in place and inserts `id=5` → **5 rows, key not duplicated**.
4. An **incremental query** from the latest commit returns **only the changed records** (`id=2`, `id=5`).
5. The **`.hoodie/` timeline + Parquet** objects are present on RustFS.
