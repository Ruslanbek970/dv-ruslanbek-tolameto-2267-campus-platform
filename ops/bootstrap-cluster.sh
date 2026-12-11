#!/usr/bin/env bash
# First-boot platform install on the k3s server (called from EC2 user data).
# Installs namespaces, External Secrets, kube-prometheus-stack, Loki and Alloy (k3s HelmCharts),
# then the objects that need their CRDs (secret store, alert rules, dashboards).
set -euo pipefail
usage() { echo "Usage: bootstrap-cluster.sh   (as root on the k3s server; exit 2 if CRDs never appear)"; }
[[ "${1:-}" == "-h" ]] && { usage; exit 0; }

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PREFIX="${PREFIX:-dv-ruslanbek-tolameto-2267}"
export KUBECONFIG=/etc/rancher/k3s/k3s.yaml

echo "[bootstrap] platform charts"
kubectl apply -k "$ROOT/k8s/platform"
# k3s ships CoreDNS with 1 replica; 2 replicas + the PDB in traefik-ha.yaml survive a node drain.
# (k3s re-applies its CoreDNS manifest on a server restart, so this runs on every bootstrap.)
kubectl -n kube-system scale deployment coredns --replicas=2

echo "[bootstrap] waiting for CRDs"
crds=(clustersecretstores.external-secrets.io externalsecrets.external-secrets.io
      servicemonitors.monitoring.coreos.com prometheusrules.monitoring.coreos.com)
for _ in $(seq 1 90); do
  missing=0
  for c in "${crds[@]}"; do kubectl get crd "$c" >/dev/null 2>&1 || missing=1; done
  [[ $missing -eq 0 ]] && break
  sleep 10
done
[[ $missing -eq 0 ]] || { echo "[bootstrap] ERROR: CRDs did not appear" >&2; exit 2; }
kubectl -n "${PREFIX}-secrets" wait --for=condition=Available deployment --all --timeout=600s

echo "[bootstrap] secret store, alert rules, dashboards"
for _ in $(seq 1 10); do
  kubectl apply -k "$ROOT/k8s/platform/crd" && break   # ESO webhook may need a moment
  sleep 15
done
echo "[bootstrap] done"
