# Lab 1 — Single-node Basics & the S3 Object Model

**Goal:** stand up one RustFS node and learn the object-storage data model — buckets, keys, and
objects — by driving it with the `mc` client and the web console.

## The idea

A RustFS deployment is one or more identical **nodes**. Each speaks the **S3 HTTP API** (port 9000) and,
optionally, serves a **web console** (port 9001). There is no separate metadata master — any node can
handle any request. This lab runs exactly one node with one disk: the smallest thing that can store an
object.

The data model has just three nouns:

- **Bucket** — a flat, named container (names ≥ 3 characters).
- **Key** — an object's name within a bucket, e.g. `2026/07/data.csv`. The `/` is just part of the
  string; there are **no real directories**.
- **Object** — the immutable bytes plus metadata (size, ETag checksum, content-type).

```
mc / SDK ──(S3 over HTTP :9000)──▶  RustFS node  ──▶  disk (/data)
                                     console :9001
```

A second container in this lab runs `mc` (the MinIO client), preconfigured with an alias `rfs` pointing
at the node — so every command below talks to a real, running S3 server.

## Run it

```bash
make up       # start the node + mc client, wait until the S3 API is ready
make demo     # narrated tour: mb, pipe (upload), ls, stat, cat, cp, rm, rb
make verify   # automated PASS/FAIL checks
make ui       # console http://localhost:9001  (rustfsadmin / rustfsadmin)
make seed     # create a sample bucket + object (rfs/demo/hello.txt) to explore
make shell    # a shell in the mc container (seeds the sample object first)
make clean    # stop and delete volumes
```

> **Exploring in the shell?** A fresh store is **empty**, and `make demo` deletes its `demo` bucket when
> it finishes — so commands like `mc cp rfs/demo/hello.txt …` have nothing to copy until you create the
> object. `make shell` (and `make seed`) create `rfs/demo/hello.txt` for you first, so the
> copy/remove/list commands below work right away. Inside the shell the `rfs` alias is preconfigured:
>
> ```bash
> mc ls   rfs/demo
> mc cp   rfs/demo/hello.txt rfs/demo/hello.copy.txt
> mc rm   rfs/demo/hello.txt
> mc ls   rfs/demo
> ```

## What to look for

- Open the **console** at http://localhost:9001 and watch buckets/objects appear as you run the demo.
- `mc stat rfs/demo/hello.txt` shows the **ETag** — a checksum of the bytes. Upload the same content
  twice and the ETag is identical.
- `mc ls --recursive` vs `mc ls` shows that a `/` in a key is only a *display* prefix, not a folder.
- The `pipe`→`cat` round-trip shows a blob surviving a trip through object storage unchanged.

## What `make verify` checks

1. The S3 endpoint reports **ready**.
2. `mb` creates a bucket and it appears in `ls`.
3. `pipe` + `cat` round-trips an object with identical content.
4. `stat` reports the object's metadata (an ETag is present).
5. `ls` lists the object under its key.
6. `rm` deletes it.
