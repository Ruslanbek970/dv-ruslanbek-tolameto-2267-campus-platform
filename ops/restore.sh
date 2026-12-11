#!/usr/bin/env bash
# Restore one database from a backup in S3 (the latest one by default).
set -euo pipefail

usage() {
  cat <<USAGE
Usage: restore.sh <database> [latest|<s3 key>]
  restore.sh campus                 restore the newest dump of "campus"
  restore.sh campus postgres/campus/campus-20261208T022400Z.dump
Environment: PGHOST, PGUSER (default postgres), PGPASSFILE_SECRET or PGPASSWORD, BACKUP_BUCKET
Exit codes: 0 ok, 1 usage/config error, 2 no backup found, 3 download failed, 4 restore failed
USAGE
}

[[ "${1:-}" == "-h" || "${1:-}" == "--help" ]] && { usage; exit 0; }
[[ $# -lt 1 || $# -gt 2 ]] && { usage >&2; exit 1; }

DB="$1"
WHICH="${2:-latest}"
: "${PGHOST:?PGHOST is required}" "${BACKUP_BUCKET:?BACKUP_BUCKET is required}"
export PGUSER="${PGUSER:-postgres}"
if [[ -n "${PGPASSFILE_SECRET:-}" ]]; then
  PGPASSWORD="$(cat "$PGPASSFILE_SECRET")"
  export PGPASSWORD
fi

# a fresh pod may not reach the database for a few seconds (network policy sync)
for _ in $(seq 1 30); do pg_isready -q && break; sleep 2; done
pg_isready -q || { echo "[${0##*/}] ERROR: ${PGHOST} is not reachable" >&2; exit 2; }
if [[ "$WHICH" == "latest" ]]; then
  KEY="$(aws s3api list-objects-v2 --bucket "$BACKUP_BUCKET" --prefix "postgres/${DB}/" \
    --query 'sort_by(Contents,&LastModified)[-1].Key' --output text)"
  if [[ -z "$KEY" || "$KEY" == "None" ]]; then
    echo "[restore] ERROR: no backup found under s3://${BACKUP_BUCKET}/postgres/${DB}/" >&2
    exit 2
  fi
else
  KEY="$WHICH"
fi

WORKDIR="$(mktemp -d)"
trap 'rm -rf "$WORKDIR"' EXIT
echo "[restore] downloading s3://${BACKUP_BUCKET}/${KEY}"
aws s3 cp --only-show-errors "s3://${BACKUP_BUCKET}/${KEY}" "$WORKDIR/restore.dump" || { echo "[restore] ERROR: download failed" >&2; exit 3; }

echo "[restore] restoring into ${DB} on ${PGHOST} (objects are dropped and recreated)"
if ! pg_restore --clean --if-exists --no-password --single-transaction --dbname="$DB" "$WORKDIR/restore.dump"; then
  echo "[restore] ERROR: pg_restore failed" >&2
  exit 4
fi
echo "[restore] done: ${DB} restored from ${KEY}"
