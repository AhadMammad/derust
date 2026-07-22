#!/usr/bin/env bash
# Lab 6 demo — a distributed cluster keeps serving an object with a whole node stopped.
set -euo pipefail

COMPOSE="docker compose"
mc()   { $COMPOSE exec -T mc mc "$@"; }
say()  { printf '\n\033[1;34m# %s\033[0m\n' "$*"; }
node_shards() { # print, per node, whether it holds a shard for the object
	for n in node1 node2 node3 node4; do
		printf '  %s: ' "$n"
		if $COMPOSE exec -T "$n" sh -c 'find /data/cluster/object.bin -name part.1 2>/dev/null | grep -q .' 2>/dev/null; then
			echo "shard present"
		else
			echo "(no shard / node down)"
		fi
	done
}

say "The cluster is four equal nodes. Any one of them serves the whole thing:"
$COMPOSE ps

say "Write a 4 MiB object via node1. It is erasure-coded ACROSS the four nodes:"
mc mb --ignore-existing rfs/cluster
head -c 4194304 /dev/urandom | mc pipe rfs/cluster/object.bin
say "One shard landed on each node:"
node_shards

say "Now STOP a whole node (node4) — simulating a machine failure:"
$COMPOSE stop node4
sleep 2
$COMPOSE ps

say "Read the object back through node1 with node4 down. Erasure decode covers the gap:"
if mc cat rfs/cluster/object.bin > /tmp/derust-l6.out 2>/dev/null; then
	printf '\033[1;32mread OK with a node down\033[0m — %s bytes returned\n' "$(wc -c < /tmp/derust-l6.out | tr -d ' ')"
else
	printf '\033[1;31mread FAILED\033[0m\n'
fi

say "We can even WRITE while node4 is down (the cluster keeps a write quorum):"
printf 'the cluster stayed writable\n' | mc pipe rfs/cluster/written-while-degraded.txt
mc ls rfs/cluster

node_shards

say "Bring node4 back; it rejoins and heals its share of the data:"
$COMPOSE start node4
sleep 5
mc admin heal --recursive --force rfs/cluster >/dev/null 2>&1 || true
node_shards

rm -f /tmp/derust-l6.out
mc rm --recursive --force rfs/cluster >/dev/null 2>&1 || true
mc rb --force rfs/cluster >/dev/null 2>&1 || true
printf '\n\033[1;32mDemo complete.\033[0m A whole node went down and the data stayed available.\n'
