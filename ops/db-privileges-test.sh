#!/usr/bin/env bash
# Proves least privilege: app_ro cannot INSERT, app_rw cannot DROP TABLE,
# and the server rejects a password shorter than 14 characters.
set -euo pipefail
usage() { echo "Usage: db-privileges-test.sh   (env: PGHOST, SECRETS_DIR)  exit 2 if a privilege is too wide"; }
[[ "${1:-}" == "-h" ]] && { usage; exit 0; }
: "${PGHOST:?PGHOST is required}" "${SECRETS_DIR:?SECRETS_DIR is required}"

as() { PGPASSWORD="$(cat "$SECRETS_DIR/$1")" psql -X -v ON_ERROR_STOP=1 -U "$1" -d campus -c "$2" 2>&1; }
fail=0

echo "== app_ro: SELECT (allowed)";  as app_ro "SELECT count(*) AS pitches FROM items;"
echo "== app_ro: INSERT (must fail)"
if out=$(as app_ro "INSERT INTO items(title) VALUES ('should not work');"); then echo "$out"; fail=1; else echo "$out"; fi
echo "== app_rw: INSERT + DELETE (allowed)"
as app_rw "INSERT INTO items(title) VALUES ('privilege test');"
as app_rw "DELETE FROM items WHERE title = 'privilege test';"
echo "== app_rw: DROP TABLE (must fail)"
if out=$(as app_rw "DROP TABLE items;"); then echo "$out"; fail=1; else echo "$out"; fi
echo "== app_rw: CREATE TABLE (must fail)"
if out=$(as app_rw "CREATE TABLE hack(id int);"); then echo "$out"; fail=1; else echo "$out"; fi
echo "== server password policy: 13-char password (must fail)"
if out=$(PGPASSWORD="$(cat "$SECRETS_DIR/postgres")" psql -X -v ON_ERROR_STOP=1 -U postgres -d postgres \
  -c "CREATE ROLE policy_probe LOGIN PASSWORD 'Pitch2026Deck';" 2>&1); then
  echo "$out"; PGPASSWORD="$(cat "$SECRETS_DIR/postgres")" psql -X -U postgres -d postgres -c "DROP ROLE policy_probe;"; fail=1
else echo "$out"; fi

[[ $fail -eq 0 ]] && echo "RESULT: least privilege and password policy OK" || { echo "RESULT: FAILED"; exit 2; }
