-- Least-privilege roles for PostgreSQL (run by ops/db-init.sh as the superuser).
-- Passwords are read from files mounted from a Kubernetes Secret that External
-- Secrets Operator syncs from AWS Secrets Manager; they never appear in git or argv.
--   admin  : owns the databases and tables, runs DDL (migrations)
--   app_rw : the application, DML only on the app tables
--   app_ro : Grafana / reporting / postgres_exporter, SELECT only
\set ON_ERROR_STOP on
SET password_encryption = 'scram-sha-256';

SELECT format('CREATE ROLE %I LOGIN', r)
FROM unnest(ARRAY['admin', 'app_rw', 'app_ro']) AS r
WHERE NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = r) \gexec

-- ALTER ... PASSWORD sends the plain text to the server, so the passwordcheck
-- module checks it against passwordcheck.min_password_length = 14.
\set admin_pw `cat "$SECRETS_DIR/admin"`
\set rw_pw `cat "$SECRETS_DIR/app_rw"`
\set ro_pw `cat "$SECRETS_DIR/app_ro"`
-- format(%L) quotes each value; the values never appear in this file or in argv.
SELECT format('ALTER ROLE admin WITH LOGIN NOSUPERUSER NOCREATEROLE CREATEDB PASSWORD %L', :'admin_pw') \gexec
SELECT format('ALTER ROLE app_rw WITH LOGIN NOSUPERUSER NOCREATEROLE NOCREATEDB CONNECTION LIMIT 50 PASSWORD %L', :'rw_pw') \gexec
SELECT format('ALTER ROLE app_ro WITH LOGIN NOSUPERUSER NOCREATEROLE NOCREATEDB CONNECTION LIMIT 10 PASSWORD %L', :'ro_pw') \gexec
\unset admin_pw
\unset rw_pw
\unset ro_pw

-- the exporter (connects as app_ro) needs the read-only statistics views
GRANT pg_monitor TO app_ro;

SELECT format('CREATE DATABASE %I OWNER admin', d)
FROM unnest(ARRAY['campus', 'campus_staging']) AS d
WHERE NOT EXISTS (SELECT 1 FROM pg_database WHERE datname = d) \gexec
