# Lab 4 — Versioning & Lifecycle

**Goal:** use **bucket versioning** to keep (and restore) every version of an object, and **lifecycle
(ILM) rules** to expire objects automatically.

## The idea

By default, uploading to an existing key **overwrites** it — the old bytes are gone. Turn on
**versioning** for a bucket and every overwrite or delete instead keeps the previous object as an
immutable **version**, each with its own `version-id`. You can list versions, read an old one, or
restore it — a built-in undo button and a guard against accidental (or malicious) deletion.

**Lifecycle management (ILM)** goes the other way: rules automatically **expire** or transition objects
by age or prefix — e.g. "delete everything older than 30 days" — so buckets don't grow forever.

```
PUT report.txt (v1) ─┐
PUT report.txt (v2) ─┼─▶ all three kept; the key resolves to the newest (v3)
PUT report.txt (v3) ─┘     ... and you can read or restore v1 by its version-id
```

## Run it

```bash
make up       # start a single node + mc client
make demo     # enable versioning, write 3 versions, read/restore an old one, add an ILM rule
make verify   # automated PASS/FAIL checks
make clean    # stop and delete volumes
```

## What to look for

- `mc ls --versions rfs/docs/report.txt` lists **every** write, newest first, each with a `version-id`.
- The bare key returns the **current** (newest) version; `mc cat --version-id <id>` reaches any older one.
- Restoring copies an old version **over** the key, so it becomes current again — and that restore is
  itself recorded as a new version (nothing is ever lost).
- `mc ilm rule ls` shows the 30-day expiry rule that RustFS will enforce on its own.

## What `make verify` checks

1. Versioning is enabled on the bucket.
2. Three overwrites of one key are retained as **three versions**.
3. The bare key resolves to the **newest** write.
4. The **original** version is still readable by its `version-id`.
5. Restoring the original makes it **current** again.
6. A lifecycle **expiry rule** can be added and listed.
