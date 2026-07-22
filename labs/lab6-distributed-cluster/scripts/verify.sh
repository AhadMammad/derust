#!/usr/bin/env bash
# Lab 6 verification — a 4-node cluster stripes an object across nodes and keeps
# serving it with a whole node stopped.
set -euo pipefail

COMPOSE="docker compose"
mc() { $COMPOSE exec -T mc mc "$@"; }

pass() { printf '\033[1;32mPASS:\033[0m %s\n' "$*"; }
fail() { printf '\033[1;31mFAIL:\033[0m %s\n' "$*" >&2; $COMPOSE start node4 >/dev/null 2>&1 || true; exit 1; }

echo "==> Lab 6 checks"

# 1) The cluster is ready and all four nodes are running.
mc ready rfs >/dev/null 2>&1 || fail "cluster not ready"
RUNNING=$($COMPOSE ps --status running --services | grep -c '^node[1-4]$' || true)
[ "$RUNNING" -eq 4 ] || fail "expected 4 running nodes, found $RUNNING"
pass "cluster ready with all 4 nodes running"

# 2) Write an object; a shard lands on every node.
mc mb --ignore-existing rfs/cluster >/dev/null
head -c 4194304 /dev/urandom > /tmp/derust-l6v.bin
mc pipe rfs/cluster/object.bin < /tmp/derust-l6v.bin >/dev/null
for n in node1 node2 node3 node4; do
	$COMPOSE exec -T "$n" sh -c 'find /data/cluster/object.bin -name part.1 2>/dev/null | grep -q .' \
		|| fail "no shard on $n"
done
pass "object erasure-coded with a shard on all 4 nodes"

# 3) Stop a whole node; the object still reads back byte-for-byte.
$COMPOSE stop node4 >/dev/null 2>&1
sleep 2
mc cat rfs/cluster/object.bin > /tmp/derust-l6v.out 2>/dev/null || fail "read failed with node4 down"
cmp -s /tmp/derust-l6v.bin /tmp/derust-l6v.out || fail "data mismatch with node4 down"
pass "object served intact with a whole node stopped"

# 4) The cluster is still writable while degraded.
printf 'still writable\n' | mc pipe rfs/cluster/degraded.txt >/dev/null 2>&1 || fail "write failed while degraded"
GOT=$(mc cat rfs/cluster/degraded.txt | tr -d '\r')
[ "$GOT" = "still writable" ] || fail "degraded write did not read back"
pass "cluster accepted a write while a node was down"

# 5) Bring the node back; it rejoins and the cluster is ready again.
$COMPOSE start node4 >/dev/null 2>&1
ok=""
for i in $(seq 1 30); do
	if mc ready rfs >/dev/null 2>&1 && [ "$($COMPOSE ps --status running --services | grep -c '^node[1-4]$')" -eq 4 ]; then ok=1; break; fi
	sleep 2
done
[ -n "$ok" ] || fail "node4 did not rejoin the cluster"
pass "stopped node rejoined and the cluster is ready again"

rm -f /tmp/derust-l6v.bin /tmp/derust-l6v.out
mc rm --recursive --force rfs/cluster >/dev/null 2>&1 || true
mc rb --force rfs/cluster >/dev/null 2>&1 || true

printf '\n\033[1;32mLab 6 PASS\033[0m — a distributed cluster survived losing a whole node.\n'
