#!/usr/bin/env bash
# Checks that the app answers: liveness, readiness (DB + storage) and the version it runs.
set -euo pipefail

usage() {
  echo "Usage: healthcheck.sh <base-url> [expected-version]"
  echo "  healthcheck.sh http://203.0.113.10            prod"
  echo "  healthcheck.sh http://203.0.113.10/staging    staging"
  echo "Exit codes: 0 healthy, 1 usage, 2 not alive, 3 not ready, 4 wrong version"
}

[[ "${1:-}" == "-h" || "${1:-}" == "--help" ]] && { usage; exit 0; }
[[ $# -lt 1 || $# -gt 2 ]] && { usage >&2; exit 1; }
BASE="${1%/}"
EXPECTED="${2:-}"

if ! curl -fsS --max-time 5 "$BASE/healthz" >/dev/null; then
  echo "[health] DOWN: $BASE/healthz does not answer" >&2
  exit 2
fi
ready="$(curl -sS --max-time 5 -w '\n%{http_code}' "$BASE/readyz" || true)"
code="${ready##*$'\n'}"
if [[ "$code" != "200" ]]; then
  echo "[health] NOT READY ($code): ${ready%$'\n'*}" >&2
  exit 3
fi
info="$(curl -fsS --max-time 5 "$BASE/info")"
version="$(echo "$info" | sed -n 's/.*"version":"\([^"]*\)".*/\1/p')"
if [[ -n "$EXPECTED" && "$version" != "$EXPECTED" ]]; then
  echo "[health] WRONG VERSION: running $version, expected $EXPECTED" >&2
  exit 4
fi
echo "[health] OK $BASE version=$version $info"
