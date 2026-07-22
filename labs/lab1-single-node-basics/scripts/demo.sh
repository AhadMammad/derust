#!/usr/bin/env bash
# Lab 1 demo — a narrated tour of the S3 object model against a single RustFS node.
set -euo pipefail

COMPOSE="docker compose"
# Run an mc command inside the preconfigured client container ('rfs' alias is set via MC_HOST).
mc() { $COMPOSE exec -T mc mc "$@"; }
say() { printf '\n\033[1;34m# %s\033[0m\n' "$*"; }

say "Is the server up? 'mc ready' checks the S3 endpoint."
mc ready rfs

say "A brand-new deployment has no buckets. Make one (names must be >= 3 chars):"
mc mb rfs/demo
mc ls rfs

say "Upload an object by streaming content straight into a key (mc pipe reads STDIN):"
printf 'hello rustfs — this blob is stored as erasure-coded shards on disk\n' | mc pipe rfs/demo/hello.txt
mc ls rfs/demo

say "Inspect the object's metadata: size, ETag (a checksum), content-type:"
mc stat rfs/demo/hello.txt

say "Read it back out of object storage with 'mc cat':"
mc cat rfs/demo/hello.txt

say "Keys are just strings — a '/' only *looks* like a folder. Upload under a prefix:"
printf 'row1,row2,row3\n' | mc pipe rfs/demo/2026/07/data.csv
say "List recursively to see the flat namespace, then list only the 'top-level' prefix:"
mc ls --recursive rfs/demo
mc ls rfs/demo

say "Copy the object to a second key (server-side), then remove the original:"
mc cp rfs/demo/hello.txt rfs/demo/hello.copy.txt
mc rm rfs/demo/hello.txt
mc ls rfs/demo

say "Remove the whole bucket and its contents to clean up:"
mc rm --recursive --force rfs/demo
mc rb rfs/demo
mc ls rfs

printf '\n\033[1;32mDemo complete.\033[0m Explore the web console at http://localhost:9001 (rustfsadmin / rustfsadmin)\n'
