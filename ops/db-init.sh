#!/usr/bin/env bash
# Idempotent database setup: roles + password policy, databases, schema, grants.
# Runs inside the campus-ops image as the db-init Job (k8s/db/db-init-job.yaml).
set -euo pipefail

usage() {
  echo "Usage: db-init.sh            (env: PGHOST, SECRETS_DIR with files postgres, admin, app_rw, app_ro)"
  echo "Exit codes: 0 ok, 1 config error, 2 database not reachable, 3 SQL failed"
}
[[ "${1:-}" == "-h" ]] && { usage; exit 0; }
: "${PGHOST:?PGHOST is required}" "${SECRETS_DIR:?SECRETS_DIR is required}"
SQL_DIR="${SQL_DIR:-/opt/campus/sql}"
export PGUSER=postgres PGDATABASE=postgres PGOPTIONS='-c client_min_messages=warning'
PGPASSWORD="$(cat "$SECRETS_DIR/postgres")"
export PGPASSWORD SECRETS_DIR

for i in $(seq 1 30); do
  pg_isready -q && break
  echo "[db-init] waiting for ${PGHOST} ($i/30)"; sleep 5
done
pg_isready -q || { echo "[db-init] ERROR: ${PGHOST} is not reachable" >&2; exit 2; }

psql -X -q -f "$SQL_DIR/roles.postgresql.sql" || exit 3
for db in campus campus_staging; do
  psql -X -q -d "$db" -v db="$db" -f "$SQL_DIR/schema.postgresql.sql" || exit 3
  echo "[db-init] ${db}: schema and grants OK"
done
echo "[db-init] done"
