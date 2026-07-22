#!/usr/bin/env bash
# Lab 4 demo — bucket versioning keeps every overwrite; lifecycle rules expire objects.
set -euo pipefail

COMPOSE="docker compose"
mc()  { $COMPOSE exec -T mc mc "$@"; }
say() { printf '\n\033[1;34m# %s\033[0m\n' "$*"; }

say "Create a bucket and turn ON versioning:"
mc mb --ignore-existing rfs/docs
mc version enable rfs/docs
mc version info rfs/docs

say "Write the SAME key three times. Without versioning each would clobber the last:"
printf 'draft one\n'   | mc pipe rfs/docs/report.txt
printf 'draft two\n'   | mc pipe rfs/docs/report.txt
printf 'final draft\n' | mc pipe rfs/docs/report.txt

say "Every write is preserved as an immutable version (newest first):"
mc ls --versions rfs/docs/report.txt
mc stat rfs/docs/report.txt

say "The plain key returns the CURRENT version:"
mc cat rfs/docs/report.txt

say "Read the ORIGINAL version directly by its version-id:"
OLDEST=$(mc ls --versions --json rfs/docs/report.txt 2>/dev/null | sed -n 's/.*"versionId":"\([^"]*\)".*/\1/p' | tail -1)
echo "oldest version-id: $OLDEST"
mc cat --version-id "$OLDEST" rfs/docs/report.txt

say "Oops — we want the original back. Restore it by copying that version over the key:"
mc cp --version-id "$OLDEST" rfs/docs/report.txt rfs/docs/report.txt
say "Current content is the original again (and the restore is itself a new version):"
mc cat rfs/docs/report.txt

say "Lifecycle (ILM): auto-expire objects under this bucket after 30 days:"
mc ilm rule add --expire-days 30 rfs/docs
mc ilm rule ls rfs/docs

#mc rm --recursive --force --versions rfs/docs >/dev/null 2>&1 || true
#mc rb --force rfs/docs >/dev/null 2>&1 || true
printf '\n\033[1;32mDemo complete.\033[0m Versioning is your undo button; ILM is your janitor.\n'
