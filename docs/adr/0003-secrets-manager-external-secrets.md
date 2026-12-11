# 0003. Secrets: AWS Secrets Manager -> External Secrets Operator -> files in pods

- Status: accepted

## Context
DB passwords (postgres, admin, app_rw, app_ro), the app `SECRET_KEY` and the Grafana admin password
must live in a cloud secret manager, reach pods without being copied by hand, never appear in git,
images, Terraform state in git or CI logs, and be rotatable.

## Decision
- Terraform creates **empty secret placeholders** `dv-ruslanbek-tolameto-2267/<name>` in AWS Secrets
  Manager. `ops/seed-secrets.sh` writes random values (24 chars; never printed).
- **External Secrets Operator** (Helm, in the cluster) reads them with the **node instance role**
  (LabInstanceProfile through IMDSv2, hop limit 2) - no access keys in the cluster.
- `ExternalSecret` objects create Kubernetes `Secret`s every minute (`refreshInterval: 1m`).
- The app mounts its Secret as files and reads `DB_PASSWORD_FILE`, `SECRET_KEY_FILE`.
- Rotation: `ops/rotate-db-password.sh app_rw` writes a new value to Secrets Manager, forces an ESO
  sync, runs `ALTER ROLE` through the db-init Job and restarts the app with a rolling restart.

## Alternatives
- **SSM Parameter Store SecureString**: free, but no built-in rotation hooks; ESO supports both.
- **A CI job that runs `kubectl create secret`**: secrets would pass through CI and drift.
- **Sealed Secrets / SOPS in git**: encrypted secrets in git, but the task requires a cloud manager.

## Consequences
+ One source of truth; a changed value reaches the cluster in <= 1 minute.
- The app reads secrets at start-up, so a rotation needs a rolling restart (done by the script,
  zero downtime thanks to `maxUnavailable: 0`).
- Every pod on a node could call Secrets Manager through the node role; acceptable in Learner Lab
  (no IRSA). In a real account we would use IRSA / EKS Pod Identity per service account.
