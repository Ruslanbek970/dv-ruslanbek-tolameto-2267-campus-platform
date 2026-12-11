# 0005. CI/CD: GitHub-hosted CI gates, self-hosted runner with the instance role for CD

- Status: accepted

## Context
Learner Lab cannot create the IAM role needed for GitHub OIDC, and its keys expire every few hours.
CD must still push to ECR and deploy to the cluster without long-lived cloud keys in GitHub.

## Decision
- **CI** (`ci.yml`, every PR and main) runs on GitHub-hosted runners with no cloud access:
  lint + tests, gitleaks (full history), pip-audit, Terraform validate + `trivy config`,
  image build + `trivy image` (HIGH/CRITICAL fail), password-policy check. All are required checks.
- **CD** (`cd.yml`, `release.yml`, `rollback.yml`) runs on a **self-hosted runner on the k3s server**
  that gets AWS credentials from LabInstanceProfile. No AWS secrets exist in GitHub.
  - merge to main -> build, push `<sha>` tags to ECR -> deploy to **staging**
  - tag `v*` -> add the semver tag to the same image digest -> GitHub Release ->
    deploy to **prod** after approval in the `prod` Environment
  - rollback -> `rollback.yml` with any earlier tag, or `kubectl rollout undo`
- ECR tags are **immutable**, `latest` is never used (`deploy.sh` refuses it).
- Self-hosted jobs never run on `pull_request`, so code from a fork can't reach the runner.

## Consequences
+ No long-lived keys; the image that passed staging is byte-for-byte the one in prod.
- The runner lives on the cluster node; after `terraform destroy` it must be registered again
  (`ops/install-runner.sh` with a 1-hour registration token).
