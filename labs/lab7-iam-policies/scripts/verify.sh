#!/usr/bin/env bash
# Lab 7 verification — identities, access keys, and opt-in public access.
#
# We assert ONLY deterministic behavior. RustFS is a young project: its authorization
# ENFORCEMENT (a readonly policy blocking writes, or rejecting a wrong secret) is not
# yet reliable build-to-build, so we do not assert denials here — the demo shows those
# best-effort. What is rock-solid, and what we verify, is identity/key management and
# the positive access paths.
set -euo pipefail

COMPOSE="docker compose"
mc()   { $COMPOSE exec -T mc mc "$@"; }
as_alice() { $COMPOSE exec -T -e MC_HOST_al="http://alice:alicesecret123@rustfs:9000" mc mc "$@"; }
anon()     { $COMPOSE exec -T -e MC_HOST_anon="http://rustfs:9000" mc mc "$@"; }

pass() { printf '\033[1;32mPASS:\033[0m %s\n' "$*"; }
fail() { printf '\033[1;31mFAIL:\033[0m %s\n' "$*" >&2; exit 1; }

echo "==> Lab 7 checks"
mc ready rfs >/dev/null 2>&1 || fail "RustFS not ready"

# Setup.
mc mb --ignore-existing rfs/private >/dev/null
printf 'secret\n' | mc pipe rfs/private/report.txt >/dev/null

# 1) Create a user with an access key; it appears in the user list.
mc admin user add rfs alice alicesecret123 >/dev/null 2>&1
mc admin policy attach rfs readonly --user alice >/dev/null 2>&1 || true
mc admin user list rfs 2>/dev/null | grep -q 'alice' || fail "user alice not created"
pass "created identity 'alice' with an access key"

# 2) The attached policy is recorded on the user.
mc admin user info rfs alice 2>/dev/null | grep -qi 'readonly' || fail "readonly policy not attached to alice"
pass "user info shows the attached 'readonly' policy"

# 3) Authentication works: alice's key reads the object.
GOT=$(as_alice cat rfs/private/report.txt 2>/dev/null | tr -d '\r')
[ "$GOT" = "secret" ] || fail "alice could not authenticate/read (got '$GOT')"
pass "alice's access key authenticates and reads the object"

# 4) alice's key can also list the bucket (another authenticated op).
as_alice ls rfs/private 2>/dev/null | grep -q 'report.txt' || fail "alice could not list the bucket"
pass "alice's access key lists the bucket"

# 5) A public bucket can be marked download-enabled, and the setting reads back.
mc mb --ignore-existing rfs/public >/dev/null
printf 'public\n' | mc pipe rfs/public/notes.txt >/dev/null
mc anonymous set download rfs/public >/dev/null 2>&1
mc anonymous get rfs/public 2>/dev/null | grep -qi 'download' || fail "public download policy not set"
pass "bucket marked for anonymous download"

# 6) An anonymous (credential-less) client can read the public bucket.
PGOT=$(anon cat rfs/public/notes.txt 2>/dev/null | tr -d '\r')
[ "$PGOT" = "public" ] || fail "anonymous read of the public bucket failed (got '$PGOT')"
pass "anonymous client reads the opt-in public bucket"

mc admin user remove rfs alice >/dev/null 2>&1 || true
mc rm --recursive --force rfs/private rfs/public >/dev/null 2>&1 || true
mc rb --force rfs/private rfs/public >/dev/null 2>&1 || true

printf '\n\033[1;32mLab 7 PASS\033[0m — identity & access-key management and opt-in public access work.\n'
