# Lab 5 — S3 API Features

**Goal:** go beyond `put`/`get` and exercise the parts of the S3 API that real applications lean on:
**multipart upload**, **object tags**, **presigned URLs**, and **range GETs**.

## The idea

The S3 API is small but has a few features worth seeing directly:

- **Multipart upload** — big objects are uploaded as independent **parts** (in parallel, retryable),
  then the server stitches them into one object. You can tell an object was multipart by its **ETag**:
  it looks like `<hash>-<N>`, where `N` is the number of parts.
- **Object tags** — searchable `key=value` labels attached to an object, separate from its bytes (used
  by lifecycle rules, cost reporting, access policies).
- **Presigned URL** — a time-limited link that carries an **AWS SigV4 signature** in its query string.
  Anyone with the link can fetch the object for its lifetime — no credentials required — which is how
  "share this file" and browser uploads work.
- **Range GET** — ask for a byte range (`Range: bytes=0-99`) and the server returns just those bytes
  with **HTTP 206 Partial Content** — the basis of resumable downloads and video seeking.

This lab adds a credential-less **`curl`** container to prove a presigned URL works over plain HTTP —
and that the *same* URL without its signature is refused.

## Run it

```bash
make up       # start RustFS + mc + a curl client
make demo     # multipart upload, tags, a presigned URL fetched by curl, a range GET
make verify   # automated PASS/FAIL checks
make clean    # stop and delete volumes
```

## What to look for

- `mc stat` shows the multipart object's ETag ending in **`-4`** (four 16 MiB parts of a 64 MiB file).
- The `curl` container holds **no credentials**, yet the **presigned** URL returns `HTTP 200`; the same
  path **without** the signature returns `403`.
- The range request returns `HTTP 206` and exactly **100 bytes**, not the whole 64 MiB.

## What `make verify` checks

1. A 64 MiB multipart upload produces a **4-part ETag**.
2. The reassembled object has an **identical sha256** to the source (integrity).
3. Object **tags** are set and read back.
4. A **presigned URL** is fetched by a credential-less client (`HTTP 200`).
5. The **unsigned** request is **denied** (not 200) — the signature is what grants access.
6. A **range GET** returns `HTTP 206` with exactly **100 bytes**.
