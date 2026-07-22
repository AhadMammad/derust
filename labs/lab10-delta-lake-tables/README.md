# Lab 10 — Delta Lake Tables on RustFS

**Goal:** build a **Delta Lake** table on RustFS, catalogued in the Hive Metastore, and use Delta's
hallmark features: **ACID** `UPDATE`/`DELETE`, atomic **`MERGE`** (upsert), a queryable **transaction
log** (`DESCRIBE HISTORY`), and **time travel** by version.

## The idea

Delta Lake is another **open table format** over Parquet-in-object-storage (the alternative to Iceberg
from Lab 9). Its defining structure is the **transaction log** — a `_delta_log/` directory of ordered
JSON commits next to the Parquet data. Every write appends one atomic commit, which gives you:

- **ACID** `UPDATE`/`DELETE`/`MERGE` on otherwise-immutable objects.
- **`MERGE`** — the "upsert": match a source against the target and update-or-insert in one transaction.
- **Time travel** — read the table `VERSION AS OF n` (or `TIMESTAMP AS OF`), since every version is a log
  entry.

Here Delta uses Spark's built-in **`spark_catalog`** (backed by the **Hive Metastore**), so the table is
registered in the catalog with `provider = delta`, and its files live on RustFS at
`s3a://warehouse/lakehouse.db/events/`.

```
Spark ── CREATE/INSERT/UPDATE/MERGE ──►  Delta transaction log (_delta_log/*.json)
                                          + Parquet data files          ┐
Hive Metastore ── provider=delta, location ──────────────────────────►  │ on RustFS
```

Same five-service stack as Lab 9 (rustfs, mc, postgres, hive-metastore, spark).

## Run it

```bash
make build    # one-time: build the Spark + metastore images (shared with the other lakehouse labs)
make up       # start the stack; waits for RustFS, the bucket, and the metastore
make demo     # headless spark-submit: create a Delta table, UPDATE/DELETE/MERGE, history, time travel
make verify   # automated PASS/FAIL checks
make notebook # print the JupyterLab URL for the interactive notebook
make clean    # stop everything and delete volumes
```

> Same heads-up as Lab 9: heavier stack, the metastore is amd64 (emulated on Apple Silicon), and the
> one-time `make build` needs internet.

## What to look for

- `DESCRIBE HISTORY lakehouse.events` lists one row per commit: `CREATE TABLE`, `WRITE`, `UPDATE`,
  `DELETE`, `MERGE`.
- The `MERGE` updates `id=2` **and** inserts `id=5` in a single atomic statement.
- `VERSION AS OF <load version>` returns the original four rows — the log lets you read any past state.
- `mc ls --recursive rfs/warehouse | grep lakehouse.db/events` shows the **`_delta_log/`** JSON commits
  alongside the `part-*.snappy.parquet` data files. The catalog stores only `provider=delta` + the
  location; the truth is the log on RustFS.

## What `make verify` checks

1. The table is **registered in the Hive Metastore** with `provider = delta`.
2. `INSERT` yields the **exact row count** (4).
3. Row-level **`UPDATE` + `DELETE`** apply (3 rows, one updated).
4. **`MERGE`** upserts (id=2 updated, id=5 inserted; 4 rows).
5. **`DESCRIBE HISTORY`** shows a version per commit.
6. **Time travel** to the initial load returns the original data.
7. The **`_delta_log/` + Parquet** objects are present on RustFS.
