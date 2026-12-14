#!/usr/bin/env bash
# shellcheck disable=SC2119 # mysql_root reads SQL from stdin and is called without args
# Zero-downtime rotation of the app_rw MySQL password:
#   1. generate a password that meets the policy (>=14 chars, symbol)
#   2. ALTER USER ... RETAIN CURRENT PASSWORD (old and new both valid)
#   3. write it to AWS Secrets Manager
#   4. force External Secrets to sync, wait for the k8s Secret to change
#   5. rollout restart the app, verify /readyz
#   6. ALTER USER ... DISCARD OLD PASSWORD
# The password is never printed or passed on a command line.
set -Eeuo pipefail
# shellcheck source=ops/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

DB_USER="app_rw"
JSON_KEY="mysql_app_rw_password"

usage() {
  cat <<USAGE
Usage: $(basename "$0") [-h]

Rotates the '$DB_USER' password stored in Secrets Manager secret $SECRET_ID
(property $JSON_KEY) and in MySQL, then restarts the app.
Exit codes: 0 rotated and verified, 1 rotation failed, 2 usage/prerequisite error.
USAGE
}
case "${1:-}" in
  -h | --help) usage; exit 0 ;;
  "") ;;
  *) usage >&2; exit 2 ;;
esac
require aws kubectl jq python3 curl sha256sum

gen_password() {
  python3 - <<'PY'
import secrets, string
symbols = "!#%*+-=?^_~"
alphabet = string.ascii_letters + string.digits + symbols
while True:
    pw = "".join(secrets.choice(alphabet) for _ in range(28))
    if (sum(c in symbols for c in pw) >= 2 and any(c.isupper() for c in pw)
            and any(c.islower() for c in pw) and sum(c.isdigit() for c in pw) >= 2):
        print(pw)
        break
PY
}

NEW_PW="$(gen_password)"
[[ ${#NEW_PW} -ge 14 && "$NEW_PW" =~ [[:punct:]] ]] || die 1 "generated password violates the policy"
NEW_HASH="$(printf '%s' "$NEW_PW" | sha256sum | cut -d' ' -f1)"

log "1/6 MySQL: ALTER USER $DB_USER (retain current password during rollout)"
printf "ALTER USER '%s'@'%%' IDENTIFIED BY '%s' RETAIN CURRENT PASSWORD;\n" "$DB_USER" "$NEW_PW" |
  mysql_root || die 1 "ALTER USER failed (password policy? check validate_password)"

log "2/6 Secrets Manager: update $SECRET_ID.$JSON_KEY"
current="$(aws secretsmanager get-secret-value --secret-id "$SECRET_ID" --query SecretString --output text)" ||
  die 1 "cannot read $SECRET_ID"
# the new value goes through the environment, not jq's argv (visible in ps)
NEW_PW="$NEW_PW" jq --arg k "$JSON_KEY" '.[$k] = env.NEW_PW' <<<"$current" |
  aws secretsmanager put-secret-value --secret-id "$SECRET_ID" --secret-string file:///dev/stdin >/dev/null ||
  die 1 "put-secret-value failed (MySQL already accepts both passwords; re-run to retry)"
unset current

log "3/6 External Secrets: force sync"
for es in app-secrets mysql-secrets; do
  kc annotate "externalsecret/$es" "force-sync=$(date +%s)" --overwrite >/dev/null
done

log "4/6 waiting for Secret app-secrets to carry the new password"
for _ in $(seq 1 60); do
  got="$(kc get secret app-secrets -o jsonpath='{.data.DB_PASSWORD}' | base64 -d | sha256sum | cut -d' ' -f1)"
  [[ "$got" == "$NEW_HASH" ]] && break
  sleep 2
done
[[ "${got:-}" == "$NEW_HASH" ]] || die 1 "ESO did not sync the new password within 120s"

log "5/6 rollout restart deployment/app"
kc annotate deployment/app --overwrite "kubernetes.io/change-cause=rotate $DB_USER password at $(date -u +%FT%TZ)" >/dev/null
kc rollout restart deployment/app
kc rollout status deployment/app --timeout=180s || die 1 "app did not become ready with the new password"
code="$(curl -s -o /dev/null -w '%{http_code}' --max-time 5 "$APP_URL/readyz" || true)"
[[ "$code" == "200" ]] || die 1 "/readyz returned ${code:-nothing} after rotation"

log "6/6 MySQL: discard the old password"
printf "ALTER USER '%s'@'%%' DISCARD OLD PASSWORD;\n" "$DB_USER" | mysql_root || die 1 "DISCARD OLD PASSWORD failed"
unset NEW_PW
log "rotation of $DB_USER complete (new sha256 prefix ${NEW_HASH:0:8})"
