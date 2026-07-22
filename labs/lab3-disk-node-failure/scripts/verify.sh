#!/usr/bin/env bash
# Lab 3 verification — object survives a wiped disk, and heal restores the shard.
set -euo pipefail

COMPOSE="docker compose"
mc()     { $COMPOSE exec -T mc mc "$@"; }
rfs_sh() { $COMPOSE exec -T rustfs sh -c "$1"; }

pass() { printf '\033[1;32mPASS:\033[0m %s\n' "$*"; }
fail() { printf '\033[1;31mFAIL:\033[0m %s\n' "$*" >&2; exit 1; }

echo "==> Lab 3 checks"

# 1) Ready.
mc ready rfs >/dev/null 2>&1 || fail "RustFS S3 endpoint is not ready"
pass "RustFS reports ready"

# 2) Store an object; confirm a shard on all four disks.
mc mb --ignore-existing rfs/safe >/dev/null
head -c 4194304 /dev/urandom > /tmp/derust-l3v.bin
mc pipe rfs/safe/important.bin < /tmp/derust-l3v.bin >/dev/null
for d in rustfs0 rustfs1 rustfs2 rustfs3; do
	rfs_sh "find /data/$d/safe/important.bin -name part.1 | grep -q ." || fail "no shard on $d before failure"
done
pass "object stored with a shard on all four disks"

# 3) Wipe one disk's shard entirely (simulate a disk loss).
rfs_sh 'rm -rf /data/rustfs2/safe/important.bin'
rfs_sh 'test ! -e /data/rustfs2/safe/important.bin' || fail "failed to wipe rustfs2 shard"
pass "wiped the object's shard from disk rustfs2"

# 4) The object still reads back byte-for-byte from the surviving shards.
mc cat rfs/safe/important.bin > /tmp/derust-l3v.out 2>/dev/null || fail "read failed after disk loss"
cmp -s /tmp/derust-l3v.bin /tmp/derust-l3v.out || fail "data corrupted after disk loss"
pass "object read back byte-for-byte with one disk's shard gone"

# 5) Heal rebuilds the missing shard onto rustfs2.
mc admin heal --recursive --force rfs/safe >/dev/null 2>&1 || true
ok=""
for i in $(seq 1 15); do
	if rfs_sh "find /data/rustfs2/safe/important.bin -name part.1 | grep -q ."; then ok=1; break; fi
	sleep 2
done
[ -n "$ok" ] || fail "shard was not restored on rustfs2 after heal"
pass "heal restored the missing shard on rustfs2"

# 6) Still byte-for-byte after healing.
mc cat rfs/safe/important.bin > /tmp/derust-l3v.out2
cmp -s /tmp/derust-l3v.bin /tmp/derust-l3v.out2 || fail "data mismatch after heal"
pass "object intact after healing"

rm -f /tmp/derust-l3v.bin /tmp/derust-l3v.out /tmp/derust-l3v.out2
mc rb --force rfs/safe >/dev/null 2>&1 || true

printf '\n\033[1;32mLab 3 PASS\033[0m — data survived a lost disk and healed back to full redundancy.\n'
