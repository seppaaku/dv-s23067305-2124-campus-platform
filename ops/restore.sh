#!/usr/bin/env bash
# Restore a MySQL backup from S3 into a target database (default: a scratch
# database, so a restore test never touches production data), then compare
# row counts with the live "campus" database.
set -Eeuo pipefail
# shellcheck source=ops/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

KEY=""
TARGET_DB="campus_restore_test"
ALLOW_PROD=false

usage() {
  cat <<USAGE
Usage: $(basename "$0") [-k s3-key | -l] [-d target_db] [--allow-prod] [-h]

  -k KEY        object key, e.g. mysql/2026/12/13/campus-20261213T010800Z.sql.gz
  -l            use the latest backup (default when -k is not given)
  -d DB         target database (default: $TARGET_DB); it is dropped and recreated
  --allow-prod  allow -d campus (real disaster recovery; you will be asked to confirm)

Exit codes: 0 restored and verified, 1 restore/verification failed, 2 usage error.
USAGE
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    -k) KEY="${2:-}"; shift 2 ;;
    -l) KEY=""; shift ;;
    -d) TARGET_DB="${2:-}"; shift 2 ;;
    --allow-prod) ALLOW_PROD=true; shift ;;
    -h | --help) usage; exit 0 ;;
    *) usage >&2; exit 2 ;;
  esac
done

require aws kubectl gzip
[[ "$TARGET_DB" =~ ^[A-Za-z0-9_]+$ ]] || die 2 "invalid database name: $TARGET_DB"
if [[ "$TARGET_DB" == "campus" ]]; then
  $ALLOW_PROD || die 2 "refusing to overwrite production db 'campus' without --allow-prod"
  read -r -p "Type 'restore campus' to overwrite production data: " answer
  [[ "$answer" == "restore campus" ]] || die 2 "aborted"
fi

BUCKET="$(backups_bucket)"
if [[ -z "$KEY" ]]; then
  KEY="$(aws s3api list-objects-v2 --bucket "$BUCKET" --prefix mysql/ \
    --query 'sort_by(Contents, &LastModified)[-1].Key' --output text)" || die 1 "cannot list s3://$BUCKET/mysql/"
  [[ -n "$KEY" && "$KEY" != "None" ]] || die 1 "no backups found in s3://$BUCKET/mysql/"
fi
log "restoring s3://$BUCKET/$KEY into database '$TARGET_DB'"

# shellcheck disable=SC2016 # backticks are SQL identifier quotes
printf 'DROP DATABASE IF EXISTS `%s`; CREATE DATABASE `%s` CHARACTER SET utf8mb4;\n' "$TARGET_DB" "$TARGET_DB" |
  mysql_root || die 1 "cannot (re)create database $TARGET_DB"

aws s3 cp --only-show-errors "s3://$BUCKET/$KEY" - | gzip -dc | mysql_root "$TARGET_DB" ||
  die 1 "import failed"
log "import finished, verifying row counts"

count_rows() {
  # prints "table<TAB>rows" for every base table of database $1
  local db="$1" tables t
  tables="$(printf "SELECT table_name FROM information_schema.tables WHERE table_schema='%s' AND table_type='BASE TABLE' ORDER BY 1;\n" "$db" |
    mysql_root -N -B)"
  for t in $tables; do
    # shellcheck disable=SC2016 # backticks are SQL identifier quotes
    printf '%s\t%s\n' "$t" "$(printf 'SELECT COUNT(*) FROM `%s`.`%s`;\n' "$db" "$t" | mysql_root -N -B)"
  done
}

restored="$(count_rows "$TARGET_DB")"
[[ -n "$restored" ]] || die 1 "restored database $TARGET_DB has no tables"
grep -q '^items' <<<"$restored" || die 1 "table 'items' missing in restored database"

live=""
[[ "$TARGET_DB" != "campus" ]] && live="$(count_rows campus || true)"

printf '\n%-24s %12s %12s\n' "TABLE" "RESTORED" "LIVE(campus)"
while IFS=$'\t' read -r table rows; do
  live_rows="$(awk -F'\t' -v t="$table" '$1==t {print $2}' <<<"$live")"
  printf '%-24s %12s %12s\n' "$table" "$rows" "${live_rows:--}"
done <<<"$restored"
echo
log "restore test OK (live counts can be higher: writes after the backup are expected)"
