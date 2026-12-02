#!/usr/bin/env bash
# Recreate a database and apply: [test shim] + migrations [+ synthetic seed].
#   DATABASE_URL=... scripts/db/reset.sh <dbname> [--shim] [--seed]
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
DB="${1:?database name}"; shift
BASE="${DATABASE_URL:-$("$ROOT/scripts/db/local-pg.sh" url)}"
ADMIN_URL="${BASE%/*}/postgres"
URL="${BASE%/*}/$DB"
SHIM=0; SEED=0
for a in "$@"; do case "$a" in --shim) SHIM=1;; --seed) SEED=1;; esac; done
psql "$ADMIN_URL" -qX -v ON_ERROR_STOP=1 -c "drop database if exists \"$DB\" with (force)" -c "create database \"$DB\""
P=(psql "$URL" -qX -v ON_ERROR_STOP=1)
[ $SHIM = 1 ] && "${P[@]}" -f "$ROOT/supabase/tests/shim/supabase_shim.sql"
for f in "$ROOT"/supabase/migrations/*.sql; do "${P[@]}" -f "$f"; done
[ $SEED = 1 ] && "${P[@]}" -f "$ROOT/supabase/seed/synthetic_dev_fixtures.sql"
echo "$URL"
