#!/usr/bin/env bash
# Deploys one immutable image tag (git SHA or semver, never "latest") to staging or prod.
# Runs on the k3s server: by the self-hosted GitHub Actions runner (instance role) or by hand.
#   1. DB layer (StatefulSet, exporter, backup CronJob) with the campus-ops image
#   2. db-init Job (roles, schema, grants) and wait for it
#   3. app overlay with the campus-app image, then wait for the rollout
#   4. health check through the ingress; on failure: kubectl rollout undo
set -euo pipefail

usage() {
  echo "Usage: deploy.sh <staging|prod> <image-tag>"
  echo "  deploy.sh staging 3f2a9c1     (CD on main, git SHA tag)"
  echo "  deploy.sh prod v1.2.0         (release / rollback, semver tag)"
  echo "Exit codes: 0 ok, 1 usage, 2 image not in ECR, 3 db-init failed, 4 rollout failed (rolled back), 5 unhealthy"
}
[[ "${1:-}" == "-h" ]] && { usage; exit 0; }
[[ $# -ne 2 ]] && { usage >&2; exit 1; }
ENV="$1"; TAG="$2"
[[ "$ENV" == "staging" || "$ENV" == "prod" ]] || { usage >&2; exit 1; }
[[ "$TAG" == "latest" ]] && { echo "refusing to deploy 'latest'" >&2; exit 1; }

PREFIX="${PREFIX:-dv-ruslanbek-tolameto-2267}"
REGION="${AWS_REGION:-us-east-1}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
NS="${PREFIX}-${ENV}"
DEPLOY="${PREFIX}-app"
export KUBECONFIG="${KUBECONFIG:-$HOME/.kube/config}"

ACCOUNT="$(aws sts get-caller-identity --query Account --output text)"
REGISTRY="${ACCOUNT}.dkr.ecr.${REGION}.amazonaws.com"
for repo in campus-app campus-ops; do
  if ! aws ecr describe-images --region "$REGION" --repository-name "${PREFIX}-${repo}" --image-ids imageTag="$TAG" >/dev/null 2>&1; then
    echo "[deploy] ERROR: ${PREFIX}-${repo}:${TAG} is not in ECR" >&2
    exit 2
  fi
done
GIT_SHA="$(aws ecr describe-images --region "$REGION" --repository-name "${PREFIX}-campus-app" --image-ids imageTag="$TAG" \
  --query 'imageDetails[0].imageTags' --output text | tr '\t' '\n' | grep -Ev '^v[0-9]' | head -1 || true)"
echo "[deploy] ${ENV} <- ${TAG} (git ${GIT_SHA:-?}) from ${REGISTRY}"

# kustomize overlays generated next to the repo (kustomize needs relative paths)
WORK="${ROOT}/.deploy/${ENV}"
rm -rf "$WORK"; mkdir -p "$WORK/db" "$WORK/db-init" "$WORK/app"
images() {
  cat <<YAML
images:
  - { name: campus-app, newName: ${REGISTRY}/${PREFIX}-campus-app, newTag: "${TAG}" }
  - { name: campus-ops, newName: ${REGISTRY}/${PREFIX}-campus-ops, newTag: "${TAG}" }
YAML
}
{ echo "resources: [../../../k8s/db]"; images; } >"$WORK/db/kustomization.yaml"
{ echo "resources: [../../../k8s/db/init]"; images; } >"$WORK/db-init/kustomization.yaml"
{
  echo "resources: [../../../k8s/app/overlays/${ENV}]"
  images
  cat <<YAML
configMapGenerator:
  - name: ${PREFIX}-app-config
    behavior: merge
    literals: [APP_VERSION=${TAG}, GIT_SHA=${GIT_SHA:-unknown}]
YAML
} >"$WORK/app/kustomization.yaml"

echo "[deploy] 1/4 database layer"
kubectl apply -k "$WORK/db"
kubectl -n "${PREFIX}-db" rollout status statefulset/"${PREFIX}-postgres" --timeout=300s

echo "[deploy] 2/4 db-init job"
kubectl -n "${PREFIX}-db" delete job "${PREFIX}-db-init" --ignore-not-found --wait=true
kubectl apply -k "$WORK/db-init"
if ! kubectl -n "${PREFIX}-db" wait --for=condition=complete job/"${PREFIX}-db-init" --timeout=300s; then
  kubectl -n "${PREFIX}-db" logs job/"${PREFIX}-db-init" --tail=50 || true
  exit 3
fi

echo "[deploy] 3/4 app rollout in ${NS}"
kubectl apply -k "$WORK/app"
kubectl -n "$NS" annotate deployment "$DEPLOY" kubernetes.io/change-cause="deploy ${TAG}" --overwrite >/dev/null
if ! kubectl -n "$NS" rollout status deployment/"$DEPLOY" --timeout=300s; then
  echo "[deploy] rollout failed, rolling back" >&2
  kubectl -n "$NS" rollout undo deployment/"$DEPLOY"
  kubectl -n "$NS" rollout status deployment/"$DEPLOY" --timeout=300s || true
  exit 4
fi

echo "[deploy] 4/4 health check"
BASE="http://127.0.0.1"; [[ "$ENV" == "staging" ]] && BASE="http://127.0.0.1/staging"
for _ in 1 2 3 4 5 6; do
  "$ROOT/ops/healthcheck.sh" "$BASE" "$TAG" && { echo "[deploy] ${ENV} is running ${TAG}"; exit 0; }
  sleep 5
done
exit 5
