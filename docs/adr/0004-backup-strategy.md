# 0004. PostgreSQL backups: nightly pg_dump to S3, 14-day lifecycle, tested restore

- Status: accepted
- Variant: `backup_cron_utc = 24 2 * * *`, `backup_retention_days = 14`

## Context
The database is self-hosted (StatefulSet on a local-path PVC on one node). A lost node or a bad
DELETE must be recoverable, and the backup must leave the node.

## Decision
- A Kubernetes **CronJob** runs `ops/backup.sh` every day at **02:24 UTC** (`timeZone: Etc/UTC`,
  `concurrencyPolicy: Forbid`) in the `campus-ops` image (postgres 18 client + AWS CLI).
- `pg_dump --format=custom` of `campus` and `campus_staging`, uploaded to
  `s3://dv-ruslanbek-tolameto-2267-backups/postgres/<db>/<db>-<UTC stamp>.dump` with the node role.
- The bucket has an S3 **lifecycle rule that expires `postgres/` objects after 14 days**, public
  access blocked, SSE-S3 encryption.
- `ops/restore.sh <db> [latest|<key>]` restores with `pg_restore --clean --single-transaction`.
  The restore is tested (drop data -> restore latest -> rows are back), see the report.
- An alert `PostgresBackupMissing` fires if there was no successful backup in 26 hours.

## Alternatives
- **pgBackRest / WAL-G with PITR**: smaller RPO, but more moving parts than this project needs.
- **EBS snapshots**: crash-consistent only, tied to the volume, and harder to restore one database.

## Consequences
+ Simple, portable dumps; restore works on any PostgreSQL 18.
- RPO is up to 24 h (nightly). For this app that is accepted; WAL archiving is the next step.
