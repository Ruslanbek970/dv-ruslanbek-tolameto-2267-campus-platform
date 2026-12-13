# Changelog

All notable changes to this project. Format: [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), versions follow [SemVer](https://semver.org/).
## [Unreleased]

### Added
- Demo video (3–5 min) linked in the README
- `compose.release.yaml`: run the released image from ECR with `docker compose`
- Evidence for the destroy + apply from zero, the scheduled backup and the compose run (`docs/evidence/o16`–`o21`)

### Fixed
- Grafana: the backup age panel stays green until the 26 h alert threshold

## [1.1.1] - 2026-12-12

### Added
- `docs/evidence/`: raw drill logs (HPA, node drain, backup/restore, rotation, releases, rollback)
- README: known limitations and next steps found by the drills

## [1.1.0] - 2026-12-12

Resilience fixes found by the drills on 2026-12-11, and a smaller image.

### Changed
- App image on Alpine with only the drivers this variant uses (S3 + PostgreSQL): 487 MB -> 220 MB (#22)

### Fixed
- Ingress survives a node drain: Traefik and CoreDNS run 2 replicas with PodDisruptionBudgets; the drain drill went from 97 failed requests to 0 (#20)
- PostgreSQL is no longer restarted by its liveness probe when the node is CPU-starved: longer probe timeouts, CPU request 500m (#21)
- Prometheus scrapes Grafana under its /grafana sub-path (#23)

## [1.0.0] - 2026-12-11

First production release of the Startup Pitches platform.

### Added
- Variant applied: theme Startup Pitches, password policy min 14 characters, symbol not required (#12)
- CI security gates on every PR: ruff + pytest, gitleaks (full history), Trivy image scan, pip-audit, terraform validate + trivy config, password-policy check (#13)
- Terraform: VPC 10.135.0.0/16 with public/private subnets, NAT instance, least-privilege security groups (no SSH), two k3s nodes, ECR, S3 backups with 14-day lifecycle, Secrets Manager placeholders, remote state in S3 (#14)
- Self-hosted PostgreSQL 18 StatefulSet with admin / app_rw / app_ro roles, server-side passwordcheck (min 14), nightly backup CronJob at 02:24 UTC, restore script (#15)
- Kubernetes platform: External Secrets Operator, kube-prometheus-stack with alert rules (5xx > 4 %, p95 > 500 ms), Loki + Alloy (7-day retention), app with HPA at 60 % CPU, staging and prod overlays (#16)
- CD: staging on every merge to main, prod release behind approval, rollback workflow, self-hosted runner with the instance role (#18)
- README with architecture, deploy and rollback docs; ADRs 0001-0005

### Fixed
- S3 buckets declared through a CloudFormation stack because the Learner Lab SCP blocks a read that `aws_s3_bucket` needs (#17)
- Backup and restore wait for the database: a brand-new pod is rejected by the network policy for a few seconds (#18)
