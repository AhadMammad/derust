#!/usr/bin/env bash
# Lab 1 verification — proves basic S3 object read/write works end-to-end.
set -euo pipefail

COMPOSE="docker compose"
mc() { $COMPOSE exec -T mc mc "$@"; }

pass() { printf '\033[1;32mPASS:\033[0m %s\n' "$*"; }
fail() { printf '\033[1;31mFAIL:\033[0m %s\n' "$*" >&2; exit 1; }

echo "==> Lab 1 checks"

# 1) The S3 endpoint reports ready.
mc ready rfs >/dev/null 2>&1 || fail "RustFS S3 endpoint is not ready"
pass "RustFS reports ready on the S3 endpoint"

# 2) mb creates a bucket and it shows up in the listing.
mc mb --ignore-existing rfs/verify >/dev/null
mc ls rfs | grep -q 'verify/' || fail "bucket 'verify' was not created"
pass "mb created the 'verify' bucket"

# 3) put + get round-trips content byte-for-byte.
CONTENT="derust-lab1-$(date +%s)-payload"
printf '%s\n' "$CONTENT" | mc pipe rfs/verify/v.txt
GOT=$(mc cat rfs/verify/v.txt | tr -d '\r')
[ "$GOT" = "$CONTENT" ] || fail "cat mismatch: expected '$CONTENT', got '$GOT'"
pass "pipe/cat round-trip preserved content"

# 4) stat reports the object with a non-empty ETag.
mc stat rfs/verify/v.txt 2>/dev/null | grep -qi 'ETag' || fail "stat did not report an ETag"
pass "stat reports object metadata (ETag present)"

# 5) ls lists the object under its key.
mc ls rfs/verify | grep -q 'v.txt' || fail "ls did not list v.txt"
pass "ls lists the object"

# 6) rm removes it.
mc rm rfs/verify/v.txt >/dev/null
if mc stat rfs/verify/v.txt >/dev/null 2>&1; then fail "object still exists after rm"; fi
pass "rm removed the object"

# Clean up the bucket so re-runs start fresh.
mc rb --force rfs/verify >/dev/null 2>&1 || true

printf '\n\033[1;32mLab 1 PASS\033[0m — a single RustFS node stores and serves S3 objects.\n'
