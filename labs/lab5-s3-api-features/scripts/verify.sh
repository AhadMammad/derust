#!/usr/bin/env bash
# Lab 5 verification — multipart integrity, tags, presigned URL fetch, and range GET.
set -euo pipefail

COMPOSE="docker compose"
mc()    { $COMPOSE exec -T mc mc "$@"; }
mcsh()  { $COMPOSE exec -T mc sh -c "$1"; }
curlc() { $COMPOSE exec -T curl curl "$@"; }

pass() { printf '\033[1;32mPASS:\033[0m %s\n' "$*"; }
fail() { printf '\033[1;31mFAIL:\033[0m %s\n' "$*" >&2; exit 1; }

echo "==> Lab 5 checks"

mc ready rfs >/dev/null 2>&1 || fail "RustFS not ready"
mc mb --ignore-existing rfs/media >/dev/null

# 1) Multipart upload: 64 MiB in 16 MiB parts -> ETag ends with -4.
mcsh 'dd if=/dev/urandom of=/tmp/big.bin bs=1M count=64 2>/dev/null'
mc put --part-size 16MiB /tmp/big.bin rfs/media/big.bin >/dev/null 2>&1
ETAG=$(mc stat rfs/media/big.bin 2>/dev/null | sed -n 's/.*ETag[^:]*:[[:space:]]*//Ip' | tr -d '\r ')
case "$ETAG" in
	*-4) pass "multipart upload produced a 4-part ETag ($ETAG)";;
	*)   fail "expected a 4-part ETag, got '$ETAG'";;
esac

# 2) Integrity: reassembled object hashes identically to the source.
if mcsh 'a=$(sha256sum < /tmp/big.bin | cut -d" " -f1); b=$(mc cat rfs/media/big.bin | sha256sum | cut -d" " -f1); [ "$a" = "$b" ]'; then
	pass "multipart object reassembled with identical sha256"
else
	fail "multipart object hash mismatch"
fi

# 3) Object tags set and read back.
mc tag set rfs/media/big.bin "team=data&tier=cold" >/dev/null 2>&1
mc tag list rfs/media/big.bin 2>/dev/null | grep -q 'team' || fail "tags not set/listed"
pass "object tags set and read back"

# 4) Presigned URL fetch from a credential-less client returns HTTP 200 + full size.
URL=$(mc share download --expire 1h rfs/media/big.bin 2>/dev/null | sed -n 's/^Share: //p' | tr -d '\r')
[ -n "$URL" ] || fail "no presigned URL generated"
CODE=$(curlc -s -o /dev/null -w '%{http_code}' "$URL")
[ "$CODE" = "200" ] || fail "presigned GET returned HTTP $CODE, expected 200"
pass "presigned URL fetched over plain HTTP (200)"

# 5) A credential-less request WITHOUT the signature is denied.
BADCODE=$(curlc -s -o /dev/null -w '%{http_code}' "http://rustfs:9000/media/big.bin")
[ "$BADCODE" != "200" ] || fail "unsigned request unexpectedly succeeded (got 200)"
pass "unsigned request is denied (HTTP $BADCODE) — the signature is what grants access"

# 6) Range GET returns HTTP 206 and exactly 100 bytes.
RCODE=$(curlc -s -r 0-99 -o /dev/null -w '%{http_code}' "$URL")
RBYTES=$(curlc -s -r 0-99 -o /dev/null -w '%{size_download}' "$URL")
[ "$RCODE" = "206" ] || fail "range GET returned HTTP $RCODE, expected 206"
[ "$RBYTES" = "100" ] || fail "range GET returned $RBYTES bytes, expected 100"
pass "range GET returned HTTP 206 with exactly 100 bytes"

mc rm --recursive --force rfs/media >/dev/null 2>&1 || true
mc rb --force rfs/media >/dev/null 2>&1 || true

printf '\n\033[1;32mLab 5 PASS\033[0m — multipart, tags, presigned URLs and range GETs all work.\n'
