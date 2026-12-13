#!/usr/bin/env bash
# CI gate: the running app must enforce the variant password policy
# (min length 14, symbol required, upper/lower/digit, not a common password).
# Calls POST /api/admin/check-password for known weak and strong examples.
set -Eeuo pipefail

BASE_URL="${1:-${BASE_URL:-http://localhost:8000}}"

usage() {
  cat <<USAGE
Usage: $(basename "$0") [base_url]   (default http://localhost:8000)

Exit codes: 0 policy enforced, 1 at least one example was misclassified,
            2 usage error / app unreachable.
USAGE
}
case "${1:-}" in -h | --help) usage; exit 0 ;; esac
for c in curl jq; do
  command -v "$c" >/dev/null || { echo "$c is required" >&2; exit 2; }
done

# Must be REJECTED (ok=false)
WEAK=(
  "Sh0rt#Pw"              # 8 chars: too short
  "Abcdefghijk1#"         # 13 chars: one below the minimum
  "CodingChallenge2026"   # 19 chars but no symbol
  "password"              # common password
  "password123"           # common password
  "Passw0rdPassw0rd"      # no symbol
  "coding#challenge2026"  # no upper case
  "CODING#CHALLENGE2026"  # no lower case
  "Coding#Challenges!!"   # no digit
)
# Must be ACCEPTED (ok=true)
STRONG=(
  "Short1!"  # 7 chars: demo, must make CI fail
  "Abcdefghijk1#x"         # exactly 14 chars with a symbol
  "Coding#Challenge2026"
  "Zh-Miramuly_s23067305"
  "Tr0ub4dor&3-Horse-Battery"
)

for _ in $(seq 1 30); do
  curl -fsS --max-time 2 "$BASE_URL/healthz" >/dev/null 2>&1 && break
  sleep 1
done
curl -fsS --max-time 2 "$BASE_URL/healthz" >/dev/null || { echo "app not reachable at $BASE_URL" >&2; exit 2; }

MISMATCH=0
check() {
  local expected="$1" pw="$2" body ok
  body="$(jq -cn --arg p "$pw" '{password: $p}')"
  ok="$(curl -fsS --max-time 5 -H 'content-type: application/json' -d "$body" \
    "$BASE_URL/api/admin/check-password" | jq -r '.ok')" || { echo "request failed" >&2; exit 2; }
  if [[ "$ok" == "$expected" ]]; then
    printf '  [ OK ] %-28s ok=%s\n' "${pw:0:4}*** (${#pw} chars)" "$ok"
  else
    printf '  [FAIL] %-28s ok=%s, expected %s\n' "${pw:0:4}*** (${#pw} chars)" "$ok" "$expected"
    MISMATCH=1
  fi
}

echo "Weak passwords (must be rejected):"
for pw in "${WEAK[@]}"; do check false "$pw"; done
echo "Strong passwords (must be accepted):"
for pw in "${STRONG[@]}"; do check true "$pw"; done

if ((MISMATCH)); then
  echo "PASSWORD POLICY CHECK FAILED"
  exit 1
fi
echo "Password policy enforced (min 14, symbol required)."
