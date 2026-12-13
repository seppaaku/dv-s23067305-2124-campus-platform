#!/usr/bin/env bash
# One-shot platform health check: app endpoints, pods, MySQL, backup freshness.
set -Eeuo pipefail
# shellcheck source=ops/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

MAX_BACKUP_AGE_H=26
SKIP_BACKUP=false

usage() {
  cat <<USAGE
Usage: $(basename "$0") [-u base_url] [--max-backup-age HOURS] [--skip-backup] [-h]

Checks: GET /healthz and /readyz, every pod in $NAMESPACE Ready, MySQL ping,
age of the newest backup in S3 < ${MAX_BACKUP_AGE_H}h.

Exit codes: 0 all checks passed, 1 at least one check failed, 2 usage/prerequisite error.
USAGE
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    -u) APP_URL="${2:-}"; shift 2 ;;
    --max-backup-age) MAX_BACKUP_AGE_H="${2:-}"; shift 2 ;;
    --skip-backup) SKIP_BACKUP=true; shift ;;
    -h | --help) usage; exit 0 ;;
    *) usage >&2; exit 2 ;;
  esac
done
[[ "$MAX_BACKUP_AGE_H" =~ ^[0-9]+$ ]] || die 2 "--max-backup-age must be an integer"
require curl kubectl jq

FAILED=0
pass() { printf '  [ OK ] %s\n' "$*"; }
fail() {
  printf '  [FAIL] %s\n' "$*"
  FAILED=1
}

echo "Health check for $NAMESPACE at $APP_URL ($(date -u +%FT%TZ))"

for path in /healthz /readyz; do
  code="$(curl -s -o /dev/null -w '%{http_code}' --max-time 5 "$APP_URL$path" || true)"
  if [[ "$code" == "200" ]]; then
    pass "GET $path -> $code"
  else
    fail "GET $path -> ${code:-no answer}"
  fi
done

not_ready="$(kc get pods -o json | jq -r '
  .items[]
  | select(.status.phase != "Succeeded")
  | select([.status.conditions[]? | select(.type=="Ready" and .status=="True")] | length == 0)
  | .metadata.name')" || not_ready="(kubectl failed)"
if [[ -z "$not_ready" ]]; then
  pass "all pods Ready ($(kc get pods --no-headers --field-selector=status.phase=Running | wc -l) running)"
else
  fail "pods not Ready: $(tr '\n' ' ' <<<"$not_ready")"
fi

# shellcheck disable=SC2016 # expanded inside the pod, on purpose
if kc exec mysql-0 -c mysql -- sh -c 'MYSQL_PWD="$MYSQL_ROOT_PASSWORD" mysqladmin -uroot -h127.0.0.1 ping --silent' >/dev/null 2>&1; then
  pass "MySQL ping"
else
  fail "MySQL ping"
fi

if $SKIP_BACKUP; then
  echo "  [SKIP] backup age"
else
  require aws
  last="$(aws s3api list-objects-v2 --bucket "$(backups_bucket)" --prefix mysql/ \
    --query 'sort_by(Contents, &LastModified)[-1].LastModified' --output text 2>/dev/null || true)"
  if [[ -z "$last" || "$last" == "None" ]]; then
    fail "no backup found in s3://$(backups_bucket)/mysql/"
  else
    age_h=$((($(date -u +%s) - $(date -u -d "$last" +%s)) / 3600))
    if ((age_h < MAX_BACKUP_AGE_H)); then
      pass "last backup ${age_h}h old ($last)"
    else
      fail "last backup ${age_h}h old (> ${MAX_BACKUP_AGE_H}h): $last"
    fi
  fi
fi

if ((FAILED)); then
  echo "RESULT: UNHEALTHY"
  exit 1
fi
echo "RESULT: HEALTHY"
