#!/usr/bin/env bash
# MySQL logical backup -> gzip -> S3.
# Runs inside the backup CronJob (k8s/50-backup.yaml), mounted from the
# ConfigMap "backup-script". Self-contained on purpose (no lib.sh).
#
# Object key: s3://$BACKUP_BUCKET/mysql/YYYY/MM/DD/campus-<UTC timestamp>.sql.gz
set -Eeuo pipefail

STAGE="all"
WORKDIR="${BACKUP_WORKDIR:-/backup}"
DB_NAME="${DB_NAME:-campus}"
MYSQL_HOST="${MYSQL_HOST:-mysql}"
MYSQL_USER="${MYSQL_USER:-admin}"
BACKUP_PREFIX="${BACKUP_PREFIX:-mysql}"

usage() {
  cat <<USAGE
Usage: $(basename "$0") [--stage dump|upload|all] [--workdir DIR]

  dump    mysqldump --single-transaction | gzip  ->  \$WORKDIR/<file>.sql.gz
  upload  aws s3 cp the file written by "dump" and verify it in S3
  all     dump and upload in one pipe (needs mysqldump, gzip and aws locally)

Environment:
  MYSQL_PWD       password of \$MYSQL_USER (from Secret mysql-secrets)  [required]
  BACKUP_BUCKET   destination bucket                                    [upload/all]
  MYSQL_HOST=$MYSQL_HOST MYSQL_USER=$MYSQL_USER DB_NAME=$DB_NAME BACKUP_PREFIX=$BACKUP_PREFIX

Exit codes: 0 ok, 1 backup failed, 2 usage error.
USAGE
}

log() { printf '[backup %s] %s\n' "$(date -u +%H:%M:%SZ)" "$*" >&2; }

while [[ $# -gt 0 ]]; do
  case "$1" in
    --stage) STAGE="${2:-}"; shift 2 ;;
    --workdir) WORKDIR="${2:-}"; shift 2 ;;
    -h | --help) usage; exit 0 ;;
    *) usage >&2; exit 2 ;;
  esac
done

TS="$(date -u +%Y%m%dT%H%M%SZ)"
DATE_PATH="$(date -u +%Y/%m/%d)"
FILE="${DB_NAME}-${TS}.sql.gz"
KEY="${BACKUP_PREFIX}/${DATE_PATH}/${FILE}"

dump_cmd() {
  # --single-transaction: consistent InnoDB snapshot without locking writes.
  # No --databases: the dump can be restored into any target database.
  mysqldump --host="$MYSQL_HOST" --user="$MYSQL_USER" \
    --single-transaction --quick --routines --triggers --events \
    --no-tablespaces --set-gtid-purged=OFF --default-character-set=utf8mb4 \
    "$DB_NAME"
}

stage_dump() {
  [[ -n "${MYSQL_PWD:-}" ]] || { log "MYSQL_PWD is not set"; exit 2; }
  mkdir -p "$WORKDIR"
  log "dumping $DB_NAME from $MYSQL_HOST as $MYSQL_USER"
  if ! dump_cmd | gzip -9 >"$WORKDIR/$FILE"; then
    rm -f "$WORKDIR/$FILE" # never leave a partial dump behind for the upload step
    log "mysqldump failed"
    exit 1
  fi
  gzip -t "$WORKDIR/$FILE" || { log "gzip integrity check failed"; exit 1; }
  printf '%s\n' "$KEY" >"$WORKDIR/KEY"
  printf '%s\n' "$FILE" >"$WORKDIR/FILE"
  log "dump ok: $FILE ($(wc -c <"$WORKDIR/$FILE") bytes)"
}

verify_upload() {
  local size
  size="$(aws s3api head-object --bucket "$BACKUP_BUCKET" --key "$1" --query ContentLength --output text)" ||
    { log "uploaded object not found: $1"; exit 1; }
  [[ "$size" -gt 100 ]] || { log "uploaded object is suspiciously small: $size bytes"; exit 1; }
  log "upload ok: s3://$BACKUP_BUCKET/$1 ($size bytes)"
}

stage_upload() {
  [[ -n "${BACKUP_BUCKET:-}" ]] || { log "BACKUP_BUCKET is not set"; exit 2; }
  [[ -f "$WORKDIR/KEY" ]] || { log "no dump found in $WORKDIR (run --stage dump first)"; exit 1; }
  local key file
  key="$(cat "$WORKDIR/KEY")"
  file="$(cat "$WORKDIR/FILE")"
  aws s3 cp --only-show-errors --sse AES256 "$WORKDIR/$file" "s3://$BACKUP_BUCKET/$key" ||
    { log "aws s3 cp failed"; exit 1; }
  verify_upload "$key"
}

stage_all() {
  [[ -n "${MYSQL_PWD:-}" ]] || { log "MYSQL_PWD is not set"; exit 2; }
  [[ -n "${BACKUP_BUCKET:-}" ]] || { log "BACKUP_BUCKET is not set"; exit 2; }
  log "streaming dump of $DB_NAME to s3://$BACKUP_BUCKET/$KEY"
  dump_cmd | gzip -9 | aws s3 cp --only-show-errors --sse AES256 - "s3://$BACKUP_BUCKET/$KEY" ||
    { log "backup pipeline failed"; exit 1; }
  verify_upload "$KEY"
}

case "$STAGE" in
  dump) stage_dump ;;
  upload) stage_upload ;;
  all) stage_all ;;
  *) usage >&2; exit 2 ;;
esac
