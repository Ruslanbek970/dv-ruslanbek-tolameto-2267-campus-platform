# Evidence logs

Raw command output from the drills on 2026-12-11/12 (run on the k3s server through SSM, prompt shown as `ruslan@k3s-server`). The report quotes trimmed parts of these files.

| File | What it shows |
|---|---|
| `tf-apply-1.txt`, `tf-apply-2.txt` | first `terraform apply`, second apply after moving S3 to a CloudFormation stack |
| `seed-secrets.txt` | secrets written to Secrets Manager (no values printed) |
| `o1-cluster.txt` | nodes, platform pods, node identity (`assumed-role/LabRole`) |
| `o2-db-roles.txt` | least privilege (`app_ro` INSERT denied, `app_rw` DROP denied), `\du`, `\dp`, password policy 14 |
| `o3-backup.txt` | backup job → S3, lifecycle rule |
| `o4-hpa.txt`, `o4b-hey.txt` | HPA 2 → 6 under `hey` load, all responses 200 |
| `o5-request-id.txt` | request traced by `request_id` |
| `o6-restore.txt` | delete rows → restore from S3 → rows back |
| `o7-rotation.txt` | `app_rw` password rotation end to end |
| `o8-node-drain*.txt` | drain drill: blocked by a bare pod, 97 failures (1 Traefik replica), 0 failures after PR #20 |
| `o9-images.txt` | ECR tags/digests, immutable repos, image size, non-root `id`, image history |
| `o10-tf-plan-sg.txt` | clean `terraform plan`, security group rules |
| `o11`–`o13`, `o15` | v1.0.0 release, rollback workflow, `rollout undo`, v1.1.0 release: prod probe 0 failures |
| `o14-k8s-overview.txt` | workloads, ExternalSecrets, Prometheus targets, alert rules |
| `o16-terraform-destroy.txt` | `terraform destroy`: 36 resources destroyed (11 Dec 2026, 23:24–23:27 UTC) |
| `o17-terraform-apply-from-zero.txt` | `terraform apply` from zero: 36 added, new Elastic IP 54.156.144.172 |
| `o18-seed-after-rebuild.txt`, `o19-restore-after-rebuild.txt` | secrets seeded again (no values printed), database restored from the pre-destroy dump |
| `o20-scheduled-backup.txt` | the CronJob ran on schedule at 02:24 UTC and uploaded both dumps to S3 |
| `o21-compose-release-image.txt` | `docker compose` running the released v1.1.1 image from ECR with PostgreSQL: healthy, CRUD works, 13-character password rejected, runs as uid 10001 |
