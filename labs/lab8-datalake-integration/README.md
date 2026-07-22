# Lab 8 — RustFS as an S3 Data Lake

**Goal:** use RustFS as the storage layer of a **data lake** — store **Parquet** files as objects and
query them **in place** with DuckDB straight over the S3 API, with no database server and no load step.

## The idea

A "data lake" is just this: **columnar files (Parquet) in object storage**, plus a **query engine** that
reads them where they lie. There's no always-on database — storage (RustFS) and compute (DuckDB) are
decoupled and scale independently. Because RustFS speaks S3, any S3-native engine — DuckDB, Spark,
Trino, pandas — works by pointing its endpoint at RustFS.

This lab uses **DuckDB** with its `httpfs` extension. DuckDB both **writes** Parquet to RustFS and
**reads** it back, addressing objects as `s3://bucket/key`:

```
DuckDB ──COPY … TO 's3://lake/events.parquet'──▶  RustFS  (Parquet stored as an erasure-coded object)
DuckDB ◀─SELECT … FROM 's3://lake/events.parquet'──  RustFS  (scanned in place, filters pushed down)
```

The S3 wiring is four settings: the endpoint (`rustfs:9000`), path-style URLs, no TLS, and the access
key/secret.

> **Needs internet on first run.** `make up` installs DuckDB's `httpfs` extension into the DuckDB
> container (a one-time download). After that the queries run against RustFS with no external calls.
> The DuckDB image is `linux/amd64`, so on Apple Silicon it runs under emulation (works, just slower).

## Run it

```bash
make up       # start RustFS + mc + DuckDB, and pre-install DuckDB's httpfs
make demo     # DuckDB writes Parquet to RustFS, queries it in place, writes a derived table back
make verify   # automated PASS/FAIL checks
make clean    # stop and delete volumes
```

## What to look for

- After DuckDB's `COPY … TO 's3://lake/…'`, **`mc ls rfs/lake`** shows the Parquet as a normal RustFS
  object — the same erasure-coded storage as every other lab.
- `SELECT … FROM read_parquet('s3://lake/events.parquet')` returns results **without any import** — the
  scan reads the object directly over S3, and `WHERE`/`GROUP BY` are pushed into the Parquet reader.
- The derived `score_histogram.parquet` written back to the bucket shows the full **read → transform →
  write** ETL loop living entirely on RustFS.

## What `make verify` checks

1. RustFS is ready and DuckDB's **httpfs** is loaded.
2. DuckDB **writes** a Parquet dataset to RustFS over S3.
3. The Parquet is a **real object** in the bucket (mc sees it).
4. An in-place query returns the **exact row count** (5000).
5. A deterministic aggregate is **correct** (100 distinct scores).
6. A **filtered** query over the lake works (2500 rows with `score >= 50`).
7. DuckDB **writes a derived Parquet** back to the lake (the ETL loop).
