# Lab 3 — Disk Failure & Self-Healing

**Goal:** prove that an erasure-coded object survives losing a disk, and watch RustFS **heal** — rebuild
the missing shard — to restore full redundancy.

## The idea

From Lab 2: a 4-disk erasure set stores **2 data + 2 parity** shards, and any **2 of the 4** shards can
reconstruct the object. So the set tolerates losing **any two** disks with **zero data loss** — a read
simply decodes from whichever shards survive.

Losing a disk leaves the object **readable but under-protected** (fewer spare shards). RustFS therefore
**heals**: it recomputes the lost shards from the survivors and writes them onto a healthy disk, back to
full redundancy. Healing runs automatically in the background and can also be triggered on demand with
`mc admin heal`.

```
before:  [s0][s1][s2][s3]         all four shards present
loss:    [s0][s1][ ✗ ][s3]        read still works: decode from any 2
heal:    [s0][s1][s2*][s3]        s2 recomputed from survivors
```

This lab wipes one disk's shard directory outright, reads the object anyway, then heals.

## Run it

```bash
make up       # start a 4-disk node + mc client
make demo     # store an object, wipe a disk's shard, read it anyway, then heal
make verify   # automated PASS/FAIL checks
make heal     # trigger a heal of the whole deployment on demand
make clean    # stop and delete volumes
```

## What to look for

- After the shard on `rustfs2` is deleted, `mc cat` **still returns the exact bytes** — decoded from the
  three survivors.
- `mc admin heal` reports the object going back to green, and a `part.1` **reappears** on `rustfs2`.
- Erasure coding tolerates **M** losses (2 here). Wiping the same object from **three** disks would
  exceed the parity and the object would become unreadable — that's the durability limit.

## What `make verify` checks

1. RustFS reports ready.
2. An object is stored with a shard on **all four** disks.
3. One disk's shard is **wiped** (simulated disk loss).
4. The object still reads back **byte-for-byte** from the survivors.
5. `mc admin heal` **restores** the missing shard on the recovered disk.
6. The object is still intact after healing.
