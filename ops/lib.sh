# shellcheck shell=bash
# Shared helpers for ops/*.sh. Source it, do not execute it.
# Conventions for every ops script:
#   exit 0 = success, 1 = operation/check failed, 2 = usage or missing prerequisite.

PREFIX="${PREFIX:-dv-s23067305-2124}"
NAMESPACE="${NAMESPACE:-$PREFIX}"
AWS_REGION="${AWS_REGION:-us-east-1}"
export AWS_REGION AWS_DEFAULT_REGION="$AWS_REGION"
ECR_REPO="${ECR_REPO:-$PREFIX/app}"
SECRET_ID="${SECRET_ID:-$PREFIX/app}"
APP_URL="${APP_URL:-http://localhost}"
REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export KUBECONFIG="${KUBECONFIG:-$HOME/.kube/config}"

log() { printf '[%s] %s\n' "$(date -u +%H:%M:%S)" "$*" >&2; }
die() {
  local code="$1"
  shift
  log "ERROR: $*"
  exit "$code"
}

require() {
  local c
  for c in "$@"; do
    command -v "$c" >/dev/null 2>&1 || die 2 "missing required command: $c"
  done
}

account_id() {
  if [[ -z "${_ACCOUNT_ID:-}" ]]; then
    _ACCOUNT_ID="$(aws sts get-caller-identity --query Account --output text)" ||
      die 1 "cannot call sts:GetCallerIdentity (Learner Lab session expired? instance profile missing?)"
  fi
  printf '%s' "$_ACCOUNT_ID"
}

ecr_registry() { printf '%s.dkr.ecr.%s.amazonaws.com' "$(account_id)" "$AWS_REGION"; }
backups_bucket() { printf '%s' "${BACKUPS_BUCKET:-${PREFIX}-backups-$(account_id)}"; }
uploads_bucket() { printf '%s' "${UPLOADS_BUCKET:-${PREFIX}-uploads-$(account_id)}"; }

kc() { kubectl -n "$NAMESPACE" "$@"; }

# Replace account-specific placeholders in a manifest and print it.
render_manifest() {
  sed -e "s|UPLOADS_BUCKET_VALUE|$(uploads_bucket)|g" \
    -e "s|BACKUPS_BUCKET_VALUE|$(backups_bucket)|g" "$1"
}

# (Re)create the ECR pull secret; the systemd timer also does this every 6h.
ensure_ecr_secret() {
  local token
  token="$(aws ecr get-login-password --region "$AWS_REGION")" || die 1 "cannot get ECR login token"
  kc create secret docker-registry ecr-cred \
    --docker-server="$(ecr_registry)" --docker-username=AWS --docker-password="$token" \
    --dry-run=client -o yaml | kubectl apply -f - >/dev/null
}

# Backup script is shipped to the CronJob as a ConfigMap.
apply_backup_script() {
  kc create configmap backup-script --from-file=backup.sh="$REPO_ROOT/ops/backup.sh" \
    --dry-run=client -o yaml | kubectl apply -f -
}

# Run SQL as MySQL root inside the pod. SQL comes from stdin; the root password
# never leaves the pod (it is read from the container environment).
mysql_root() {
  # shellcheck disable=SC2016 # expanded inside the pod, on purpose
  kc exec -i mysql-0 -c mysql -- sh -c 'MYSQL_PWD="$MYSQL_ROOT_PASSWORD" exec mysql -uroot "$@"' mysql "$@"
}

ecr_tag_exists() {
  aws ecr describe-images --repository-name "$ECR_REPO" --image-ids "imageTag=$1" \
    --query 'imageDetails[0].imageDigest' --output text >/dev/null 2>&1
}
