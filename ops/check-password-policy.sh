#!/usr/bin/env bash
# CI gate: the password policy endpoint must reject every weak example and accept
# every strong one. Variant: password_min_length = 14, password_require_symbol = no.
set -euo pipefail

usage() { echo "Usage: check-password-policy.sh <base-url>   (exit 1 usage, 2 policy violated)"; }
[[ "${1:-}" == "-h" ]] && { usage; exit 0; }
[[ $# -ne 1 ]] && { usage >&2; exit 1; }
URL="${1%/}/api/admin/check-password"

# test fixtures, not real credentials
WEAK=(
  "Pitch2026Deck"      # 13 chars: one short of the minimum
  "startupseed2026x"   # no upper case
  "STARTUPSEED2026X"   # no lower case
  "StartupSeedDeckX"   # no digit
  "password123"        # common
)
STRONG=(
  "StartupSeed2026x"   # 16 chars, no symbol: allowed by the variant
  "PitchDeckRound2026"
  "Investor-Demo-2026"
)

check() { curl -fsS --max-time 5 -H 'content-type: application/json' -d "{\"password\":\"$1\"}" "$URL" | grep -o '"ok":[a-z]*' | cut -d: -f2; }

fail=0
for pw in "${WEAK[@]}"; do
  ok="$(check "$pw")"
  if [[ "$ok" == "true" ]]; then echo "FAIL weak password accepted: ${pw:0:3}*** (len ${#pw})"; fail=1; else echo "ok   weak rejected  (len ${#pw})"; fi
done
for pw in "${STRONG[@]}"; do
  ok="$(check "$pw")"
  if [[ "$ok" != "true" ]]; then echo "FAIL strong password rejected (len ${#pw})"; fail=1; else echo "ok   strong accepted (len ${#pw})"; fi
done
[[ $fail -eq 0 ]] && echo "password policy OK (min 14, symbol not required)" || exit 2
