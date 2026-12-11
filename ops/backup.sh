#!/usr/bin/env bash
# Logical backup of PostgreSQL databases to S3.
# Runs as the nightly CronJob (k8s/db/backup-cronjob.yaml, "24 2 * * *" UTC) or by hand.
set -euo pipefail

usage() {
  cat <<USAGE
Usage: backup.sh [-h]
Dumps every database in \$DATABASES with pg_dump (custom format) and uploads it to
s3://\$BACKUP_BUCKET/postgres/<db>/<db>-<UTC timestamp>.dump

Environment:
  PGHOST              database host (required)
  PGUSER              role used for the dump (default: postgres)
  PGPASSFILE_SECRET   file with that role's password (or set PGPASSWORD)
  BACKUP_BUCKET       S3 bucket (required)
  DATABASES           space separated list (default: campus)
Exit codes: 0 ok, 1 usage/config error, 2 dump failed, 3 upload failed
USAGE
}

[[ "${1:-}" == "-h" || "${1:-}" == "--help" ]] && { usage; exit 0; }
[[ $# -gt 0 ]] && { usage >&2; exit 1; }

: "${PGHOST:?PGHOST is required}" "${BACKUP_BUCKET:?BACKUP_BUCKET is required}"
export PGUSER="${PGUSER:-postgres}"
if [[ -n "${PGPASSFILE_SECRET:-}" ]]; then
  PGPASSWORD="$(cat "$PGPASSFILE_SECRET")"
  export PGPASSWORD
fi
# a fresh pod may not reach the database for a few seconds (network policy sync)
for _ in $(seq 1 30); do pg_isready -q && break; sleep 2; done
pg_isready -q || { echo "[${0##*/}] ERROR: ${PGHOST} is not reachable" >&2; exit 2; }
DATABASES="${DATABASES:-campus}"
STAMP="$(date -u +%Y%m%dT%H%M%SZ)"
WORKDIR="$(mktemp -d)"
trap 'rm -rf "$WORKDIR"' EXIT

for db in $DATABASES; do
  file="$WORKDIR/${db}-${STAMP}.dump"
  echo "[backup] dumping ${db} from ${PGHOST}"
  if ! pg_dump --format=custom --no-password --dbname="$db" --file="$file"; then
    echo "[backup] ERROR: pg_dump of ${db} failed" >&2
    exit 2
  fi
  size=$(wc -c <"$file")
  key="postgres/${db}/${db}-${STAMP}.dump"
  echo "[backup] uploading ${size} bytes to s3://${BACKUP_BUCKET}/${key}"
  if ! aws s3 cp --only-show-errors "$file" "s3://${BACKUP_BUCKET}/${key}"; then
    echo "[backup] ERROR: upload to S3 failed" >&2
    exit 3
  fi
done
echo "[backup] done ${STAMP}"
