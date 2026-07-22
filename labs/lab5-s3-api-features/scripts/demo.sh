#!/usr/bin/env bash
# Lab 5 demo — multipart upload, object tags, presigned URLs, and range GETs.
set -euo pipefail

COMPOSE="docker compose"
mc()    { $COMPOSE exec -T mc mc "$@"; }
mcsh()  { $COMPOSE exec -T mc sh -c "$1"; }
curlc() { $COMPOSE exec -T curl curl "$@"; }
say()   { printf '\n\033[1;34m# %s\033[0m\n' "$*"; }

mc mb --ignore-existing rfs/media >/dev/null 2>&1

say "MULTIPART UPLOAD: a big object is split into parts, uploaded, then reassembled."
say "Make a 64 MiB file and upload it in 16 MiB parts (so: 4 parts):"
mcsh 'dd if=/dev/urandom of=/tmp/big.bin bs=1M count=64 2>/dev/null'
mc put --part-size 16MiB /tmp/big.bin rfs/media/big.bin
say "The ETag ends in '-4' — the '-N' suffix is the multipart part count:"
mc stat rfs/media/big.bin | sed -n '/[Ee][Tt]ag/p'
say "Integrity check: the reassembled object hashes the same as the source:"
mcsh 'a=$(sha256sum < /tmp/big.bin | cut -d" " -f1); b=$(mc cat rfs/media/big.bin | sha256sum | cut -d" " -f1); [ "$a" = "$b" ] && echo "sha256 MATCH ($a)" || echo "MISMATCH"'

say "OBJECT TAGS: attach searchable key=value metadata without touching the bytes:"
mc tag set rfs/media/big.bin "team=data&tier=cold"
mc tag list rfs/media/big.bin

say "PRESIGNED URL: a time-limited link that carries its own signature — no client"
say "credentials needed. Generate one valid for 1 hour:"
URL=$(mc share download --expire 1h rfs/media/big.bin | sed -n 's/^Share: //p' | tr -d '\r')
echo "$URL"
say "Fetch it from the credential-less 'curl' container — it works because the URL is signed:"
curlc -s -o /dev/null -w 'HTTP %{http_code}, downloaded %{size_download} bytes\n' "$URL"

say "RANGE GET: ask for just the first 100 bytes (HTTP 206 Partial Content):"
curlc -s -r 0-99 -o /dev/null -w 'HTTP %{http_code}, downloaded %{size_download} bytes\n' "$URL"

mc rm --recursive --force rfs/media >/dev/null 2>&1 || true
mc rb --force rfs/media >/dev/null 2>&1 || true
printf '\n\033[1;32mDemo complete.\033[0m Multipart, tags, presigned links and ranges — the everyday S3 API.\n'
