#!/usr/bin/env bash
# Run the database test-suite (RLS, exam engine, admin workflow).
# Uses $DATABASE_URL server if set (e.g. `supabase start` DB, shim is a no-op
# there), otherwise starts a throwaway local PostgreSQL via scripts/db/local-pg.sh.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
if [ -z "${DATABASE_URL:-}" ]; then "$ROOT/scripts/db/local-pg.sh" start >/dev/null; fi
export TEST_DATABASE_URL="$("$ROOT/scripts/db/reset.sh" uksssc_test --shim | tail -1)"
cd "$ROOT/supabase/tests"
[ -d node_modules ] || npm ci --silent
node --test --test-concurrency=1 ${@:-./*.test.mjs}
