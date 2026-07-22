#!/usr/bin/env bash
# Lab 3 demo — lose a disk's shard, read the object anyway, then heal it back.
set -euo pipefail

COMPOSE="docker compose"
mc()     { $COMPOSE exec -T mc mc "$@"; }
rfs_sh() { $COMPOSE exec -T rustfs sh -c "$1"; }
say()    { printf '\n\033[1;34m# %s\033[0m\n' "$*"; }

say "Store a 4 MiB object; it is erasure-coded across all four disks:"
mc mb --ignore-existing rfs/safe
head -c 4194304 /dev/urandom > /tmp/derust-l3.bin
mc pipe rfs/safe/important.bin < /tmp/derust-l3.bin
say "Shard present on each disk:"
rfs_sh 'for d in /data/rustfs0 /data/rustfs1 /data/rustfs2 /data/rustfs3; do printf "%s: " "$d"; find "$d/safe/important.bin" -name part.1 2>/dev/null | grep -q . && echo "shard OK" || echo "no shard"; done'

say "SIMULATE A DISK FAILURE: wipe disk rustfs2's copy of the object entirely."
rfs_sh 'rm -rf /data/rustfs2/safe/important.bin'
rfs_sh 'printf "rustfs2 now holds: "; find /data/rustfs2/safe -type f 2>/dev/null | wc -l | tr -d " "; echo " files for this object"'

say "Read the object back with one of four shards gone. Erasure decode fills the gap:"
mc cat rfs/safe/important.bin > /tmp/derust-l3.out
if cmp -s /tmp/derust-l3.bin /tmp/derust-l3.out; then
  printf '\033[1;32mread OK despite the lost disk\033[0m — decoded from the 3 surviving shards\n'
else
  printf '\033[1;31mread MISMATCH\033[0m\n'
fi

say "Now HEAL: rebuild the missing shard onto the recovered disk."
mc admin heal --recursive --force rfs/safe || true

say "The shard is back on rustfs2 — full redundancy restored:"
rfs_sh 'printf "rustfs2 now holds a shard: "; find /data/rustfs2/safe/important.bin -name part.1 2>/dev/null | grep -q . && echo YES || echo NO'

rm -f /tmp/derust-l3.bin /tmp/derust-l3.out
printf '\n\033[1;32mDemo complete.\033[0m Lost a disk, kept the data, healed back to full redundancy.\n'
