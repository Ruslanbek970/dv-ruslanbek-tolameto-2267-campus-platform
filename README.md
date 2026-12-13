# Startup Pitches — campus platform (`dv-ruslanbek-tolameto-2267`)

CSS4003 DevOps 2 final project, **Ruslanbek Tolametov**.

A small FastAPI service where founders post **startup pitches** (title + pitch text + an optional
deck file), and the production platform around it: Terraform on AWS, a two-node k3s cluster,
a self-hosted PostgreSQL with least-privilege roles and nightly backups, secrets in AWS Secrets
Manager, CI security gates, Prometheus/Grafana monitoring, Loki/Alloy logging and GitHub Actions CD.

- **Live (while the Learner Lab session runs):** http://54.156.144.172/ · staging http://54.156.144.172/staging/ · Grafana http://54.156.144.172/grafana/ (the IP is `terraform output ingress_ip`)
- **Demo video (3–5 min):** _link added after recording_
- **Report:** `report/` · **ADRs:** [`docs/adr/`](docs/adr) · **Changelog:** [CHANGELOG.md](CHANGELOG.md)

## My variant

| Field | Value | Where it is applied |
|---|---|---|
| theme | Startup pitches | `APP_NAME=Startup Pitches` in [k8s/app/base/kustomization.yaml](k8s/app/base/kustomization.yaml), home page, this README |
| resource_prefix | `dv-ruslanbek-tolameto-2267` | every AWS name ([infra/terraform](infra/terraform)), namespaces and objects in [k8s/](k8s) |
| vpc_cidr | `10.135.0.0/16` | [variables.tf](infra/terraform/variables.tf): VPC, public `10.135.1.0/24`, private `10.135.11.0/24` |
| db_engine | postgresql | PostgreSQL 18 StatefulSet [k8s/db/postgres.yaml](k8s/db/postgres.yaml) |
| clickhouse_required | no | not deployed |
| cluster | k3s-2-nodes | server + agent EC2, [compute.tf](infra/terraform/compute.tf) |
| logging_stack | loki-alloy | [k8s/platform/loki.yaml](k8s/platform/loki.yaml), [alloy.yaml](k8s/platform/alloy.yaml) |
| password_min_length | 14 | `passwordcheck.min_password_length=14` in PostgreSQL, `PASSWORD_MIN_LENGTH=14`, CI job |
| password_require_symbol | no | `PASSWORD_REQUIRE_SYMBOL=false`, [ops/check-password-policy.sh](ops/check-password-policy.sh) |
| hpa_cpu_target | 60 | [k8s/app/base/hpa.yaml](k8s/app/base/hpa.yaml) |
| alert_error_rate_pct | 4 | `CampusHighErrorRate` in [monitoring/alerts](monitoring/alerts/campus-alerts.yaml) |
| alert_p95_ms | 500 | `CampusHighLatencyP95` in [monitoring/alerts](monitoring/alerts/campus-alerts.yaml) |
| backup_cron_utc | `24 2 * * *` | [k8s/db/backup-cronjob.yaml](k8s/db/backup-cronjob.yaml) |
| backup_retention_days | 14 | S3 lifecycle rule in [storage.tf](infra/terraform/storage.tf) |

## Architecture

```mermaid
flowchart LR
  user([Users]) -->|HTTP 80/443| eip[Elastic IP]
  dev([Developer]) -->|PR / tag| gh[GitHub<br/>CI gates + Environments]

  subgraph aws[AWS us-east-1 · VPC 10.135.0.0/16]
    subgraph pub[Public subnet 10.135.1.0/24]
      eip --> srv
      srv["k3s server · t3.medium<br/>Traefik ingress · NAT instance<br/>app pods · ESO<br/>GitHub runner"]
    end
    subgraph priv[Private subnet 10.135.11.0/24 · no public IP]
      agt["k3s agent · t3.large<br/>PostgreSQL 18 StatefulSet + PVC<br/>Prometheus · Alertmanager · Grafana<br/>Loki · app pods"]
    end
    agt -->|egress via NAT instance| srv
    ecr[(ECR<br/>campus-app / campus-ops)]
    sm[(Secrets Manager)]
    s3b[(S3 backups<br/>14-day lifecycle)]
    s3f[(S3 files)]
  end

  gh -->|jobs| srv
  srv -->|push sha / semver| ecr
  srv & agt -.->|pull via instance role| ecr
  sm -->|External Secrets| srv
  agt -->|pg_dump 02:24 UTC| s3b
  srv -->|attachments| s3f
```

| What | Where | Why |
|---|---|---|
| Ingress (Traefik) | server node, Elastic IP, only 80/443 open | the only thing reachable from the internet |
| NAT for the private subnet | server node (iptables MASQUERADE, source/dest check off) | no $33/month NAT gateway (free-tier guide) |
| App (`Deployment`, 2–6 pods, HPA 60 %) | both nodes, spread by topology constraint | survives a node drain |
| PostgreSQL 18 (`StatefulSet` + PVC) | agent node in the private subnet, `ClusterIP` + NetworkPolicy | never public |
| Prometheus, Grafana, Loki | agent node (PVCs) | data stays private |
| CI runner (self-hosted) | server node, instance role | CD without cloud keys |

Nodes have no SSH key and port 22 is closed: they are managed with SSM Run Command / Session Manager.
Every pod and node uses the Learner Lab instance role (`LabInstanceProfile`); there are no AWS keys on
any VM, in any pod or in GitHub.

## Repository layout

```
app/, tests/             the FastAPI service (template app + variant password policy + pitches home page)
Dockerfile, compose.yaml multi-stage non-root image; local development stack
infra/terraform/         VPC, subnets, NAT, security groups, EC2 (k3s), EIP, ECR, S3, Secrets Manager
k8s/platform/            namespaces + k3s HelmCharts: External Secrets, kube-prometheus-stack, Loki, Alloy
k8s/platform/crd/        ClusterSecretStore, Grafana secrets, alert rules, dashboards
k8s/db/                  PostgreSQL StatefulSet, exporter, backup CronJob, NetworkPolicy, db-init Job
k8s/app/                 Kustomize base + overlays staging / prod
monitoring/              PrometheusRule (alerts) and the Grafana dashboard JSON
sql/                     roles + schema for PostgreSQL (admin / app_rw / app_ro)
ops/                     backup, restore, healthcheck, deploy, rotation, bootstrap and CI scripts
.github/workflows/       ci.yml, cd.yml, release.yml, rollback.yml
docs/adr/                architecture decision records
```

## Deploy from zero

Requirements: AWS CLI with Learner Lab credentials (or CloudShell), Terraform >= 1.10, a GitHub
token that can create a runner registration token.

```bash
ops/tf-backend.sh                                  # once: S3 bucket for the Terraform state
cd infra/terraform && terraform init && terraform apply   # VPC, nodes, ECR, buckets, secret placeholders
cd ../.. && ops/seed-secrets.sh                    # random values into Secrets Manager (never printed)
# user data installs k3s on both nodes and runs ops/bootstrap-cluster.sh (platform charts) by itself

# register the CI runner on the server (token is valid 1 hour)
# token from Settings -> Actions -> Runners -> New self-hosted runner
TOKEN=<registration token>
aws ssm send-command --instance-ids "$(terraform -chdir=infra/terraform output -raw server_instance_id)" \
  --document-name AWS-RunShellScript --parameters "commands=['bash /opt/campus-platform/ops/install-runner.sh $TOKEN']"

gh workflow run cd.yml                             # build, push <sha>, deploy staging
git tag v1.0.0 && git push origin v1.0.0           # promote the same image to prod (approve in GitHub)
```

Shell on a node without SSH: `aws ssm start-session --target <instance-id>`.

## Roll back

- one workflow run: **Actions → rollback → Run workflow** (`environment=prod`, `tag=v1.0.0`), or
  `gh workflow run rollback.yml -f environment=prod -f tag=v1.0.0`
- one command on the server: `kubectl -n dv-ruslanbek-tolameto-2267-prod rollout undo deployment/dv-ruslanbek-tolameto-2267-app`
- a failed rollout is rolled back automatically by `ops/deploy.sh`.

## Operations

| Task | Command |
|---|---|
| health check | `ops/healthcheck.sh http://<ingress-ip> [expected-version]` |
| backup now | `kubectl -n dv-ruslanbek-tolameto-2267-db create job --from=cronjob/dv-ruslanbek-tolameto-2267-postgres-backup backup-manual` |
| restore latest | `kubectl -n dv-ruslanbek-tolameto-2267-db run restore --rm -i --image=<ecr>/dv-ruslanbek-tolameto-2267-campus-ops:<tag> ... -- restore.sh campus` (see report §7) |
| rotate a DB password | `ops/rotate-db-password.sh app_rw` (on the server) |
| least-privilege test | `db-privileges-test.sh` inside the campus-ops image |
| load test / HPA | `ops/load-test.sh 180s 40 prod` then `kubectl get hpa -w` |

### Troubleshooting: the app is down

1. `ops/healthcheck.sh http://<ip>` — which layer fails: `healthz` (process), `readyz` (DB/S3) or the version.
2. `kubectl -n dv-ruslanbek-tolameto-2267-prod get pods -o wide` and `kubectl describe pod <pod>` —
   CrashLoopBackOff, ImagePullBackOff (ECR credential provider), Pending (resources / node).
3. `kubectl -n dv-ruslanbek-tolameto-2267-prod logs deploy/dv-ruslanbek-tolameto-2267-app --tail=50`,
   or in Grafana Explore: `{namespace="dv-ruslanbek-tolameto-2267-prod"} | json | status >= 500`.
4. `kubectl get events -A --sort-by=.lastTimestamp | tail -20`, `kubectl get nodes`, `kubectl top nodes`.
5. On the node (`aws ssm start-session`): `systemctl status k3s` / `k3s-agent`,
   `journalctl -u k3s -n 100`, `ss -tlnp | grep -E ':80|:443|:6443'`, `curl -s localhost/healthz`.
6. Database: `kubectl -n dv-ruslanbek-tolameto-2267-db get pods,pvc`, `kubectl -n ... logs statefulset/dv-ruslanbek-tolameto-2267-postgres`,
   `pg_isready` inside the pod; Grafana panel "PostgreSQL up".
7. Bootstrap problems: `/var/log/campus-bootstrap.log` and `/var/log/cloud-init-output.log` on the node.

## CI/CD and security gates

| Gate | Tool | Workflow | Blocks merge |
|---|---|---|---|
| lint + tests | ruff, pytest | `ci.yml / lint-test` | yes |
| secrets | gitleaks (whole history) | `ci.yml / gitleaks` | yes |
| image | Trivy, HIGH/CRITICAL fail | `ci.yml / image-scan` | yes |
| dependencies | pip-audit | `ci.yml / pip-audit` | yes |
| IaC | terraform validate + `trivy config` | `ci.yml / iac-scan` | yes |
| password policy | `ops/check-password-policy.sh` | `ci.yml / password-policy` | yes |

Accepted Trivy exceptions are listed with reasons in [.trivyignore](.trivyignore).
`main` is protected: PR required, all checks above required, no force-push, no deletion.

## Monitoring and logging

- Prometheus scrapes the app (`ServiceMonitor`), node-exporter, kube-state-metrics and postgres_exporter.
- Dashboard **Startup Pitches — campus platform** ([JSON](monitoring/dashboards/campus-platform.json)):
  RED per route, error % and p95 with the alert thresholds, pods/HPA/restarts, node CPU/memory,
  PostgreSQL health, latest pitches via `app_ro`, app logs from Loki.
- Alerts: 5xx > 4 %, p95 > 500 ms, pod restarts, PostgreSQL down, backup missing, disk > 85 %.
- Logs: Alloy → Loki, 7-day retention ([ADR 0002](docs/adr/0002-logging-loki-alloy.md)).

## Cost and teardown

Running cost in us-east-1 (on-demand): t3.medium $0.0416/h + t3.large $0.0832/h + EBS 70 GB gp3
+ Elastic IP + 7 Secrets Manager secrets ≈ **$105/month if left on 24/7** (Pricing Calculator link in
the report). The Learner Lab stops the VMs when a session ends, so the real spend is a few dollars. Teardown:
`terraform destroy` removes everything except the state bucket.

## Local development

```bash
cp .env.example .env && docker compose up --build    # app + PostgreSQL on :8000
# or run the released image from ECR instead of building:
docker compose -f compose.yaml -f compose.release.yaml up -d --no-build
make venv && make test && make lint
```

## Learner Lab limitations (documented)

- No IAM role creation: all nodes and pods use `LabInstanceProfile`; GitHub OIDC is replaced by a
  self-hosted runner that uses the same instance role.
- Sessions stop the VMs after a few hours; the Elastic IP keeps the address and everything comes
  back on start.
- The lab's SCP denies `s3:GetBucketObjectLockConfiguration`, which `aws_s3_bucket` reads on every
  refresh, so the two buckets are declared in a Terraform-managed CloudFormation stack (`storage.tf`). `terraform destroy && terraform apply` rebuilds the platform from zero.

## Known limitations and next steps

Found by the drills (logs in [docs/evidence](docs/evidence)):

- **Password rotation under load is not zero-error.** PostgreSQL keeps one password per role, so between
  `ALTER ROLE` and the restart of each app pod, new connections from old pods fail
  (`password authentication failed`). It is invisible at normal traffic and showed as 5xx during the
  load test. Next step: dual credentials (old and new both valid during the switch).
- **Single PostgreSQL instance.** A restart of `postgres-0` means a few seconds of downtime for staging
  and prod; RPO is 24 h (nightly `pg_dump`). Next step: a streaming replica and WAL archiving to S3.
- **HTTP only.** Traefik also listens on 443, but there is no certificate (no domain in Learner Lab).
  Next step: a domain + cert-manager.
- **No alert notifications.** Alerts fire in Prometheus/Alertmanager and show in Grafana; no receiver
  (Telegram/Slack/email) is configured.
- Fixed already: single-replica Traefik/CoreDNS (#20), PostgreSQL restarted by its liveness probe under
  CPU starvation (#21), Grafana target not scraped (#23).
