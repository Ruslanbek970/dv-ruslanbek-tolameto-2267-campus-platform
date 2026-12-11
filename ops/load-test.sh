#!/usr/bin/env bash
# Generates load from inside the cluster with "hey" to show the HPA scaling (target 60% CPU)
# or to check that a rolling update loses no requests.
set -euo pipefail
usage() { echo "Usage: load-test.sh [duration=180s] [concurrency=40] [env=prod] [path=/]"; }
[[ "${1:-}" == "-h" ]] && { usage; exit 0; }
DUR="${1:-180s}"; CONC="${2:-40}"; ENV="${3:-prod}"; PATH_="${4:-/}"
PREFIX="${PREFIX:-dv-ruslanbek-tolameto-2267}"
NS="${PREFIX}-${ENV}"
kubectl -n "$NS" delete pod "${PREFIX}-load" --ignore-not-found --wait=true >/dev/null
kubectl -n "$NS" run "${PREFIX}-load" --restart=Never --image=williamyeh/hey:latest \
  --overrides='{"spec":{"securityContext":{"runAsNonRoot":true,"runAsUser":65534}}}' \
  -- -z "$DUR" -c "$CONC" "http://${PREFIX}-app.${NS}.svc${PATH_}"
echo "[load] running for ${DUR}; watch: kubectl -n ${NS} get hpa -w ; result: kubectl -n ${NS} logs ${PREFIX}-load"
