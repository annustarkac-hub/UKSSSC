#!/usr/bin/env bash
# Start/stop a throwaway PostgreSQL 15+/16 cluster for migration + RLS tests.
# This does NOT replace `supabase start`; it exists so CI and sandboxes without
# Docker can still run the database test-suite (with supabase/tests/shim).
#   scripts/db/local-pg.sh start|stop|url
set -euo pipefail
PORT="${UKSSSC_PG_PORT:-54329}"
DATA="${UKSSSC_PG_DIR:-${TMPDIR:-/tmp}/uksssc-pg-data}"
PGBIN="${PGBIN:-$(ls -d /usr/lib/postgresql/*/bin 2>/dev/null | sort -V | tail -1)}"
RUN=()
if [ "$(id -u)" = "0" ]; then RUN=(runuser -u postgres --); fi

case "${1:-start}" in
  start)
    if [ ! -f "$DATA/PG_VERSION" ]; then
      mkdir -p "$DATA"; [ "$(id -u)" = "0" ] && chown postgres "$DATA"
      "${RUN[@]}" "$PGBIN/initdb" -D "$DATA" -U postgres --auth=trust -E UTF8 >/dev/null
    fi
    if ! "${RUN[@]}" "$PGBIN/pg_ctl" -D "$DATA" status >/dev/null 2>&1; then
      "${RUN[@]}" "$PGBIN/pg_ctl" -D "$DATA" -o "-p $PORT -k /tmp -c listen_addresses=127.0.0.1" -l "$DATA/server.log" -w start >/dev/null
    fi
    echo "postgresql://postgres@127.0.0.1:$PORT/postgres"
    ;;
  stop) "${RUN[@]}" "$PGBIN/pg_ctl" -D "$DATA" -m fast stop ;;
  url) echo "postgresql://postgres@127.0.0.1:$PORT/postgres" ;;
  *) echo "usage: $0 start|stop|url" >&2; exit 2 ;;
esac
