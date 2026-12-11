#!/usr/bin/env bash
# Writes generated values into the Secrets Manager placeholders created by Terraform.
# Existing values are kept unless --force <name> is given. Values are never printed.
# Passwords follow the variant policy: >= 14 chars (we use 24), upper + lower + digit, no symbol needed.
set -euo pipefail
usage() {
  echo "Usage: seed-secrets.sh [--force <secret-name>]"
  echo "  seed-secrets.sh                      fill every empty secret"
  echo "  seed-secrets.sh --force db-app-rw    regenerate one (use rotate-db-password.sh for DB roles)"
  echo "Exit codes: 0 ok, 1 usage, 2 AWS error"
}
[[ "${1:-}" == "-h" ]] && { usage; exit 0; }
FORCE=""
if [[ "${1:-}" == "--force" ]]; then FORCE="${2:?}"; elif [[ $# -gt 0 ]]; then usage >&2; exit 1; fi

PREFIX="${PREFIX:-dv-ruslanbek-tolameto-2267}"
REGION="${AWS_REGION:-us-east-1}"
gen() {
  local pw
  while :; do
    pw="$(openssl rand -base64 48 | tr -dc 'A-Za-z0-9' | head -c "${1:-24}")"
    [[ "$pw" =~ [A-Z] && "$pw" =~ [a-z] && "$pw" =~ [0-9] ]] && { echo "$pw"; return; }
  done
}
for name in db-postgres db-admin db-app-rw db-app-ro app-secret-key grafana-admin; do
  id="${PREFIX}/${name}"
  if [[ "$FORCE" != "$name" ]] && aws secretsmanager get-secret-value --region "$REGION" --secret-id "$id" >/dev/null 2>&1; then
    echo "[seed] ${id}: already set, kept"; continue
  fi
  len=24; [[ "$name" == "app-secret-key" ]] && len=48
  aws secretsmanager put-secret-value --region "$REGION" --secret-id "$id" --secret-string "$(gen $len)" >/dev/null || exit 2
  echo "[seed] ${id}: new value stored (${len} chars)"
done
