#!/usr/bin/env bash
# Lab 4 verification — versioning keeps history and lets you restore; ILM rules apply.
set -euo pipefail

COMPOSE="docker compose"
mc() { $COMPOSE exec -T mc mc "$@"; }

pass() { printf '\033[1;32mPASS:\033[0m %s\n' "$*"; }
fail() { printf '\033[1;31mFAIL:\033[0m %s\n' "$*" >&2; exit 1; }

echo "==> Lab 4 checks"

# 1) Ready + versioning enabled.
mc ready rfs >/dev/null 2>&1 || fail "RustFS not ready"
mc mb --ignore-existing rfs/docs >/dev/null
mc version enable rfs/docs >/dev/null
mc version info rfs/docs 2>/dev/null | grep -qi 'enabled' || fail "versioning not enabled"
pass "versioning enabled on the bucket"

# 2) Three writes to one key are kept as three versions.
printf 'v1\n' | mc pipe rfs/docs/report.txt
printf 'v2\n' | mc pipe rfs/docs/report.txt
printf 'v3\n' | mc pipe rfs/docs/report.txt
N=$(mc ls --versions --json rfs/docs/report.txt 2>/dev/null | grep -c '"versionId"')
[ "$N" -eq 3 ] || fail "expected 3 versions, found $N"
pass "three overwrites retained as three versions"

# 3) The current version is the newest write.
CUR=$(mc cat rfs/docs/report.txt | tr -d '\r')
[ "$CUR" = "v3" ] || fail "current version is '$CUR', expected v3"
pass "current version is the latest write (v3)"

# 4) The oldest version is still readable by its version-id.
OLDEST=$(mc ls --versions --json rfs/docs/report.txt 2>/dev/null | sed -n 's/.*"versionId":"\([^"]*\)".*/\1/p' | tail -1)
[ -n "$OLDEST" ] || fail "could not extract oldest version-id"
OLD=$(mc cat --version-id "$OLDEST" rfs/docs/report.txt | tr -d '\r')
[ "$OLD" = "v1" ] || fail "oldest version is '$OLD', expected v1"
pass "the original version is retrievable by version-id"

# 5) Restoring the old version makes it current again.
mc cp --version-id "$OLDEST" rfs/docs/report.txt rfs/docs/report.txt >/dev/null 2>&1
CUR2=$(mc cat rfs/docs/report.txt | tr -d '\r')
[ "$CUR2" = "v1" ] || fail "after restore current is '$CUR2', expected v1"
pass "restored the original version as current"

# 6) A lifecycle expiry rule can be added and listed.
mc ilm rule add --expire-days 30 rfs/docs >/dev/null 2>&1 || fail "could not add ILM rule"
mc ilm rule ls rfs/docs 2>/dev/null | grep -q '30' || fail "ILM rule not listed"
pass "lifecycle expiry rule added and listed"

mc rm --recursive --force --versions rfs/docs >/dev/null 2>&1 || true
mc rb --force rfs/docs >/dev/null 2>&1 || true

printf '\n\033[1;32mLab 4 PASS\033[0m — versioning preserves and restores history; ILM automates cleanup.\n'
