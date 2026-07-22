# Lab 2 — Erasure Coding: one object, many shards

**Goal:** see how RustFS turns a single object into **data + parity shards** spread across several
disks, giving durability far more cheaply than making full copies.

## The idea

In Lab 1 the node had one disk, so an object was just stored whole. Give a node **multiple disks** and
RustFS forms an **erasure set**: every object is split into **K data shards** and **M parity shards**
(Reed–Solomon), one shard per disk. Any **K of the K+M** shards can rebuild the original, so the set
tolerates losing up to **M** disks.

This lab runs one node with **four disks**, which RustFS codes as **2 data + 2 parity** — 100% storage
overhead (vs 200% for 3× replication) while tolerating the loss of **any two** disks.

```
object ──encode──▶ [data0][data1][parity0][parity1]
                      │      │       │        │
                    disk0  disk1   disk2    disk3      (one shard each)
```

On disk, each disk holds — for every object — a `part.1` (its shard) and an `xl.meta` (the metadata
needed to reassemble it). There is no central metadata server.

## Run it

```bash
make up       # start a 4-disk node + mc client
make demo     # upload a 4 MiB object, then show the shards on each of the 4 disks
make verify   # automated PASS/FAIL checks
make disks    # dump the raw on-disk shard layout any time
make ui       # console http://localhost:9001
make clean    # stop and delete volumes
```

## What to look for

- After `make demo`, `make disks` shows **`part.1` + `xl.meta` on all four disks** for the one object.
- Each shard's size is a **fraction** of the object — it's a coded fragment, not a full copy.
- The `mc cat` round-trip proves the object is transparently **reassembled from its shards** on read.
- Compare the total on-disk footprint (~2×) to what 3× replication would cost (3×).

## What `make verify` checks

1. RustFS reports ready.
2. A 4 MiB object uploads successfully.
3. **All four disks** hold a data/parity shard (`part.1`) for the object.
4. **All four disks** hold the object's metadata (`xl.meta`).
5. The object reads back **byte-for-byte** (reassembled from shards).
6. A single shard is **smaller** than the whole object (a fragment, not a copy).
