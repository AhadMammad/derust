#!/usr/bin/env bash
# Lab 2 verification — proves an object is erasure-coded into shards across all four disks.
set -euo pipefail

COMPOSE="docker compose"
mc()     { $COMPOSE exec -T mc mc "$@"; }
rfs_sh() { $COMPOSE exec -T rustfs sh -c "$1"; }

pass() { printf '\033[1;32mPASS:\033[0m %s\n' "$*"; }
fail() { printf '\033[1;31mFAIL:\033[0m %s\n' "$*" >&2; exit 1; }

echo "==> Lab 2 checks"

# 1) Ready.
mc ready rfs >/dev/null 2>&1 || fail "RustFS S3 endpoint is not ready"
pass "RustFS reports ready"

# 2) Upload a 4 MiB random object.
mc mb --ignore-existing rfs/vault >/dev/null
head -c 4194304 /dev/urandom > /tmp/derust-l2v.bin
mc pipe rfs/vault/blob.bin < /tmp/derust-l2v.bin >/dev/null
mc stat rfs/vault/blob.bin >/dev/null 2>&1 || fail "object was not stored"
pass "uploaded a 4 MiB object"

# 3) Every one of the four disks holds a shard (part.1) for the object.
missing=""
for d in rustfs0 rustfs1 rustfs2 rustfs3; do
	if ! rfs_sh "find /data/$d/vault/blob.bin -name 'part.1' | grep -q ."; then
		missing="$missing $d"
	fi
done
[ -z "$missing" ] || fail "no shard found on disk(s):$missing"
pass "all 4 disks hold a data/parity shard (part.1)"

# 4) Every disk also holds the object's metadata file (xl.meta).
for d in rustfs0 rustfs1 rustfs2 rustfs3; do
	rfs_sh "test -f /data/$d/vault/blob.bin/xl.meta" || fail "xl.meta missing on $d"
done
pass "all 4 disks hold the object metadata (xl.meta)"

# 5) The object reads back byte-for-byte (reassembled from shards).
mc cat rfs/vault/blob.bin > /tmp/derust-l2v.out
cmp -s /tmp/derust-l2v.bin /tmp/derust-l2v.out || fail "round-trip mismatch"
pass "object reassembled from shards is byte-for-byte identical"

# 6) A single shard is smaller than the whole object (it's a fragment, not a copy).
SHARD_BYTES=$(rfs_sh 'wc -c < "$(find /data/rustfs0/vault/blob.bin -name part.1)"' | tr -d '\r ')
[ -n "$SHARD_BYTES" ] && [ "$SHARD_BYTES" -lt 4194304 ] || fail "shard size ($SHARD_BYTES B) not smaller than the 4 MiB object"
pass "each shard ($SHARD_BYTES B) is a fragment, not a full copy"

rm -f /tmp/derust-l2v.bin /tmp/derust-l2v.out
mc rb --force rfs/vault >/dev/null 2>&1 || true

printf '\n\033[1;32mLab 2 PASS\033[0m — objects are erasure-coded into shards across four disks.\n'
