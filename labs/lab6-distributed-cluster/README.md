# Lab 6 — Distributed Cluster & Node-Loss Availability

**Goal:** run RustFS as a **four-node cluster**, stripe an erasure set **across the nodes**, and prove
that an object stays available — for reads *and* writes — when a whole node goes down.

## The idea

A single node with multiple disks (Labs 2–3) survives *disk* failure, but the machine itself is a
single point of failure. A **distributed** deployment runs several nodes and stripes each erasure set
**across** them, so an object survives losing an entire node.

Key points, all visible in this lab:

- **Every node is equal.** Each is given the same list of all disks in the cluster
  (`http://node{1..4}:9000/data`), so any node can serve any request. We publish only node1's ports,
  but it answers for the whole cluster.
- **One shard per node.** With four nodes × one disk, the 2+2 erasure set puts one shard on each node —
  lose a node, lose one shard, decode from the other three.
- **Convergence on boot.** A node can't start until its peers' hostnames resolve, so the containers use
  `restart: on-failure`: whichever nodes start first crash and retry until all four are up. This is why
  `make up` can take a minute.

```
node1   node2   node3   node4
  │       │       │       │
[shard] [shard] [shard] [shard]     one 2+2 erasure set striped across the nodes
                          ▲
                   stop node4  →  reads & writes continue via the other three
```

## Run it

```bash
make up       # start 4 nodes; waits for the cluster to converge (can take ~1 min)
make demo     # write an object, stop a node, keep reading AND writing, then rejoin
make verify   # automated PASS/FAIL checks
make nodes    # show each node's status
make clean    # stop the cluster and delete volumes
```

## What to look for

- After `make up`, `make nodes` shows all four nodes `running` (some will have restarted a few times —
  that's convergence, not an error).
- During `make demo`, node4 is **stopped** yet `mc cat` still returns the full object, and a new upload
  still succeeds — the cluster keeps read and write quorum.
- When node4 restarts it **rejoins** and `mc admin heal` restores its shards.

## What `make verify` checks

1. The cluster is **ready** with all **4 nodes running**.
2. An object is erasure-coded with a **shard on every node**.
3. With a **whole node stopped**, the object still reads back **byte-for-byte**.
4. The cluster **accepts a new write** while degraded.
5. The stopped node **rejoins** and the cluster returns to ready.
