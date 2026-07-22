# derust — Learn RustFS by Running It

A self-contained, Docker Compose–based learning resource for **RustFS** — an open-source,
**S3-compatible**, high-performance **distributed object storage** system written in Rust (Apache 2.0,
a drop-in alternative to MinIO/Ceph). It pairs a fact-based, fully-offline explainer with **eight
hands-on labs**, each with its own Compose stack, `Makefile`, and an automated `make verify` that
proves the lab does what it claims.

> Object storage is how the cloud stores data at scale: named **objects** in flat **buckets**, reached
> over the **S3 HTTP API**, kept durable by **erasure coding** across many disks and nodes. These labs
> let you *see* how that works — buckets and objects, erasure-coded shards, self-healing after disk
> loss, versioning, the S3 API surface, a distributed cluster, and access control — instead of just
> reading about it.

## Contents

- **`docs/index.html`** — an illustrated (inline-SVG diagrams, no internet needed) explainer of what
  object storage is, why it exists, and how RustFS's most-used features work. Open it in any browser:

  ```bash
  make docs        # prints the path; open it in your browser
  ```

- **`labs/`** — twelve independent labs. Each is a separate Compose project you can start, explore,
  verify, and tear down on its own. Labs 1–8 cover object storage; labs 9–12 are a **lakehouse track**
  (Spark + Iceberg/Delta/Hudi + a Hive catalog) built on top of RustFS.

## Prerequisites

- **Docker** (Engine 20.10+) and **Docker Compose v2** (`docker compose ...`)
- **GNU Make**
- A few GB of free RAM/disk. Lab 6 (distributed cluster) is the heaviest of the core labs — four RustFS
  nodes.
- **For the lakehouse labs (9–12):** more RAM (Spark + a Hive Metastore + Postgres per lab), a one-time
  `make build` (with internet) to build the shared Spark/metastore images, and — on Apple Silicon — the
  `apache/hive` metastore image runs under **amd64 emulation** (works, just slower).

Verified working with Docker 24.x and Compose v2.20 using the official `rustfs/rustfs:latest` image and
the `minio/mc` client. Every lab talks to a **real, running RustFS server** over the S3 API — nothing is
mocked.

> **Why the MinIO `mc` client?** RustFS speaks the S3 protocol and the MinIO admin API, so the same
> `mc` you'd use against MinIO drives every demo here — from `mc cp` to `mc admin heal`. Each lab runs
> a small `mc` sidecar container preconfigured to talk to that lab's cluster.

## The labs

### Object storage (labs 1–8) — driven by the `mc` client

| # | Lab | What you learn | Key command to see it |
|---|-----|----------------|-----------------------|
| 1 | [Single-node basics](labs/lab1-single-node-basics/) | Buckets, objects & keys; the S3 shell; the web console | `mc mb / cp / ls / cat / rm` |
| 2 | [Erasure coding](labs/lab2-erasure-coding/) | One object → data + parity **shards** spread across 4 disks | inspect `xl.meta` + `part.1` on each disk |
| 3 | [Disk failure & healing](labs/lab3-disk-node-failure/) | Object survives a lost disk; `mc admin heal` rebuilds it | wipe a shard, read it back, then heal |
| 4 | [Versioning & lifecycle](labs/lab4-versioning-lifecycle/) | Every overwrite kept as a version; ILM auto-expiry | `mc version enable`, `mc ls --versions` |
| 5 | [S3 API features](labs/lab5-s3-api-features/) | Multipart upload, presigned URLs, tags, range GET | `mc cp` (multipart), `mc share`, `mc tag` |
| 6 | [Distributed cluster](labs/lab6-distributed-cluster/) | 4 nodes, distributed erasure set, node-loss availability | stop a node, keep reading/writing |
| 7 | [IAM & policies](labs/lab7-iam-policies/) | Users, access keys, policies, anonymous/public access | `mc admin user/policy`, `mc anonymous` |
| 8 | [Data-lake integration](labs/lab8-datalake-integration/) | RustFS as an S3 data lake: DuckDB queries Parquet in place | `SELECT ... FROM 's3://.../*.parquet'` |

### Lakehouse (labs 9–12) — Spark + Jupyter, table formats & a Hive catalog on RustFS

Run **`make build`** once first (builds the shared Spark + Hive-Metastore images). Each lab has a Jupyter
notebook for interactive use and a headless `spark-submit` job for `make demo`/`make verify`.

| # | Lab | What you learn | Key thing to see |
|---|-----|----------------|------------------|
| 9 | [Apache Iceberg](labs/lab9-iceberg-tables/) | Iceberg tables via a Hive catalog: ACID, snapshots, **time travel**, schema evolution | `SELECT ... VERSION AS OF <snapshot>` |
| 10 | [Delta Lake](labs/lab10-delta-lake-tables/) | Delta: `MERGE`, the `_delta_log` transaction log, time travel | `DESCRIBE HISTORY`, `VERSION AS OF 1` |
| 11 | [Apache Hudi](labs/lab11-hudi-tables/) | Hudi COW: primary-key **upserts**, **incremental queries**, the `.hoodie` timeline | incremental read from a commit |
| 12 | [Hive Metastore catalog](labs/lab12-hive-metastore-catalog/) | The catalog = schema + location; RustFS = data; managed vs external | peek inside the metastore's Postgres |

## Standard per-lab workflow

Every lab exposes the **same** `make` targets, so once you learn one you know them all:

```bash
cd labs/lab1-single-node-basics

make up        # start the cluster (waits until RustFS reports ready)
make demo      # run a guided, narrated walkthrough of the lab's concept
make verify    # automated assertions -> prints PASS or FAIL
make ui        # print the web console URL (http://localhost:9001)
make shell     # open a shell in the mc client container (mc already configured)
make logs      # follow container logs
make clean     # stop everything and delete the volumes (frees ports/disk)
```

Recommended first run: `make up && make demo && make verify && make clean`.

Default credentials for every lab's console and S3 API are `rustfsadmin` / `rustfsadmin`.

## Verify everything at once

From the repo root:

```bash
make verify-all   # runs each lab: up -> verify -> clean, then prints an aggregate summary
make clean-all    # tear down every lab (safety net if something was left running)
make help         # list root targets
```

Because the labs reuse the standard S3 ports (9000/9001), run them **one at a time** (or use
`verify-all`, which serialises them and cleans up between each).

## How verification works

Each lab ships `scripts/verify.sh`, which runs real S3/`mc` commands *against* the running cluster and
asserts concrete outcomes — e.g. "a 1 MiB object left a shard on all four disks", "after wiping one
disk's shard the object still read back byte-for-byte, and `mc admin heal` returned it to green", "with
one of four nodes stopped the object was still served". A failed assertion prints a red `FAIL:` line and
exits non-zero; success prints a green `PASS`. Nothing is eyeballed.

## A note on the "unsafe" disk-check flag

Labs that use multiple disks (2–6) set `RUSTFS_UNSAFE_BYPASS_DISK_CHECK=true`. RustFS normally refuses
to build an erasure set across directories that live on the **same physical device**, because in
production each disk should fail independently. In these labs every "disk" is a directory on your one
laptop drive, so we deliberately bypass that safety check — it is a **teaching convenience, never a
production setting**.
