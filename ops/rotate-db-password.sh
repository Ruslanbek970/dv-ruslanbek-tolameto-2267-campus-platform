#!/usr/bin/env bash
# Rotates one PostgreSQL role password end to end:
#   Secrets Manager -> ESO -> Kubernetes Secret -> ALTER ROLE (db-init) -> app restart -> health check
# Runs on the k3s server (instance role + kubeconfig).
set -euo pipefail
usage() { echo "Usage: rotate-db-password.sh [app_rw|app_ro|admin]   (default app_rw; exit 2 sync timeout, 3 db-init, 4 unhealthy)"; }
[[ "${1:-}" == "-h" ]] && { usage; exit 0; }
ROLE="${1:-app_rw}"
case "$ROLE" in app_rw) SECRET=db-app-rw ;; app_ro) SECRET=db-app-ro ;; admin) SECRET=db-admin ;; *) usage >&2; exit 1 ;; esac

PREFIX="${PREFIX:-dv-ruslanbek-tolameto-2267}"
REGION="${AWS_REGION:-us-east-1}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
export KUBECONFIG="${KUBECONFIG:-$HOME/.kube/config}"
DBNS="${PREFIX}-db"

NEW="$(openssl rand -base64 48 | tr -dc 'A-Za-z0-9' | head -c 24)"
until [[ "$NEW" =~ [A-Z] && "$NEW" =~ [a-z] && "$NEW" =~ [0-9] ]]; do NEW="$(openssl rand -base64 48 | tr -dc 'A-Za-z0-9' | head -c 24)"; done
want="$(printf '%s' "$NEW" | sha256sum | cut -c1-12)"

echo "[rotate] 1/5 new ${ROLE} password -> Secrets Manager ${PREFIX}/${SECRET} (sha256 ${want}...)"
aws secretsmanager put-secret-value --region "$REGION" --secret-id "${PREFIX}/${SECRET}" --secret-string "$NEW" >/dev/null
unset NEW

echo "[rotate] 2/5 force ESO sync and wait for the Kubernetes Secret"
now="$(date +%s)"
kubectl -n "$DBNS" annotate externalsecret postgres-credentials force-sync="$now" --overwrite >/dev/null
for env in prod staging; do
  kubectl -n "${PREFIX}-${env}" annotate externalsecret "${PREFIX}-app-secrets" force-sync="$now" --overwrite >/dev/null 2>&1 || true
done
for _ in $(seq 1 30); do
  got="$(kubectl -n "$DBNS" get secret postgres-credentials -o jsonpath="{.data.${ROLE}}" | base64 -d | sha256sum | cut -c1-12)"
  [[ "$got" == "$want" ]] && break
  sleep 2
done
[[ "$got" == "$want" ]] || { echo "[rotate] ERROR: secret not synced" >&2; exit 2; }
echo "[rotate]     k8s secret now has sha256 ${got}..."

echo "[rotate] 3/5 ALTER ROLE through the db-init job"
job="${PREFIX}-db-init"
kubectl -n "$DBNS" get job "$job" -o json \
  | jq 'del(.spec.selector, .spec.template.metadata.labels["controller-uid"], .spec.template.metadata.labels["batch.kubernetes.io/controller-uid"], .spec.template.metadata.labels["batch.kubernetes.io/job-name"], .spec.template.metadata.labels["job-name"], .metadata.uid, .metadata.resourceVersion, .metadata.creationTimestamp, .metadata.labels, .status)' \
  > /tmp/db-init-job.json
kubectl -n "$DBNS" delete job "$job" --wait=true
kubectl -n "$DBNS" apply -f /tmp/db-init-job.json
kubectl -n "$DBNS" wait --for=condition=complete job/"$job" --timeout=300s || exit 3

echo "[rotate] 4/5 restart consumers"
if [[ "$ROLE" == "app_rw" ]]; then
  for env in prod staging; do
    kubectl -n "${PREFIX}-${env}" rollout restart deployment "${PREFIX}-app"
    kubectl -n "${PREFIX}-${env}" rollout status deployment "${PREFIX}-app" --timeout=300s
  done
elif [[ "$ROLE" == "app_ro" ]]; then
  kubectl -n "$DBNS" rollout restart deployment "${PREFIX}-postgres-exporter"
  kubectl -n "${PREFIX}-monitoring" rollout restart deployment "${PREFIX}-kps-grafana"
fi

echo "[rotate] 5/5 health check"
"$ROOT/ops/healthcheck.sh" http://127.0.0.1 || exit 4
echo "[rotate] ${ROLE} rotated, app healthy"
