# campus-ops: PostgreSQL client tools + AWS CLI + the ops scripts.
# Used by the backup CronJob, the db-init Job and restores. Build context = repo root:
#   docker build -f ops/Dockerfile -t campus-ops .
FROM postgres:18.7-alpine
# gosu (entrypoint helper of the server image) is not needed for client tools and
# ships an old Go runtime that Trivy flags, so it is removed.
RUN apk upgrade --no-cache && apk add --no-cache bash aws-cli curl \
 && rm -f /usr/local/bin/gosu
COPY sql/*.sql /opt/campus/sql/
COPY ops/backup.sh ops/restore.sh ops/db-init.sh ops/db-privileges-test.sh ops/healthcheck.sh /usr/local/bin/
USER postgres
WORKDIR /tmp
ENTRYPOINT []
CMD ["backup.sh", "--help"]
