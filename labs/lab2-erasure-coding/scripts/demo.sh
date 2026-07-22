#!/usr/bin/env bash
# Lab 2 demo — watch one object become data + parity shards spread across four disks.
set -euo pipefail

COMPOSE="docker compose"
mc()     { $COMPOSE exec -T mc mc "$@"; }
rfs_sh() { $COMPOSE exec -T rustfs sh -c "$1"; }
say()    { printf '\n\033[1;34m# %s\033[0m\n' "$*"; }

say "This node has FOUR disks. Empty, each is just a directory:"
rfs_sh 'for d in /data/rustfs0 /data/rustfs1 /data/rustfs2 /data/rustfs3; do printf "%s -> " "$d"; ls "$d" 2>/dev/null | wc -l | tr -d " "; echo " entries"; done'

say "Create a bucket and upload a 4 MiB object of random bytes:"
mc mb --ignore-existing rfs/vault
head -c 4194304 /dev/urandom > /tmp/derust-l2.bin
mc pipe rfs/vault/blob.bin < /tmp/derust-l2.bin
mc stat rfs/vault/blob.bin | sed -n '1,6p'

say "Now look on disk. Each of the four disks holds a shard (part.1) AND a copy"
say "of the object's metadata (xl.meta) — this is the erasure set at work:"
rfs_sh 'for d in /data/rustfs0 /data/rustfs1 /data/rustfs2 /data/rustfs3; do echo "== $d =="; find "$d/vault" -type f 2>/dev/null; done'

say "Each shard is only a FRACTION of the object (data split K ways, plus parity),"
say "not a full copy. Per-disk footprint for this 4 MiB object:"
rfs_sh 'for d in /data/rustfs0 /data/rustfs1 /data/rustfs2 /data/rustfs3; do printf "%s: " "$d"; du -sh "$d/vault" 2>/dev/null | cut -f1; done'

say "Read the whole object back and confirm it is byte-for-byte identical:"
mc cat rfs/vault/blob.bin > /tmp/derust-l2.out
if cmp -s /tmp/derust-l2.bin /tmp/derust-l2.out; then
  printf '\033[1;32mround-trip OK\033[0m — the object was reassembled from its shards\n'
else
  printf '\033[1;31mround-trip MISMATCH\033[0m\n'
fi

rm -f /tmp/derust-l2.bin /tmp/derust-l2.out
printf '\n\033[1;32mDemo complete.\033[0m One object, four shards, one erasure set. (Lab 3 kills a disk.)\n'
