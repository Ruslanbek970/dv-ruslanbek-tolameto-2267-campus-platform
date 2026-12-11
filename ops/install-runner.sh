#!/usr/bin/env bash
# Installs a self-hosted GitHub Actions runner on the k3s server. CD jobs run here and use
# the instance role (LabInstanceProfile) for ECR / Secrets Manager: no cloud keys in GitHub.
# The registration token is short-lived (1 h) and passed as an argument, never stored.
set -euo pipefail
usage() { echo "Usage: install-runner.sh <registration-token> [repo-url]   (as root on the k3s server)"; }
[[ "${1:-}" == "-h" ]] && { usage; exit 0; }
[[ $# -lt 1 ]] && { usage >&2; exit 1; }
TOKEN="$1"
REPO_URL="${2:-https://github.com/Ruslanbek970/dv-ruslanbek-tolameto-2267-campus-platform}"
PREFIX="${PREFIX:-dv-ruslanbek-tolameto-2267}"

id runner >/dev/null 2>&1 || useradd -m -s /bin/bash runner
usermod -aG docker runner
mkdir -p /home/runner/.kube
cp /etc/rancher/k3s/k3s.yaml /home/runner/.kube/config
chown -R runner:runner /home/runner/.kube && chmod 600 /home/runner/.kube/config

VERSION="$(curl -fsSL https://api.github.com/repos/actions/runner/releases/latest | jq -r .tag_name | sed 's/^v//')"
DIR=/home/runner/actions-runner
mkdir -p "$DIR" && cd "$DIR"
curl -fsSL -o runner.tgz "https://github.com/actions/runner/releases/download/v${VERSION}/actions-runner-linux-x64-${VERSION}.tar.gz"
tar xzf runner.tgz && rm runner.tgz
chown -R runner:runner "$DIR"
./bin/installdependencies.sh >/dev/null
sudo -u runner ./config.sh --unattended --replace --url "$REPO_URL" --token "$TOKEN" \
  --name "${PREFIX}-runner" --labels "${PREFIX},k3s" --work _work
./svc.sh install runner
./svc.sh start
echo "[runner] ${PREFIX}-runner v${VERSION} installed"
