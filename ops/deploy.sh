#!/usr/bin/env bash
# Deploy an immutable image tag from ECR to the k3s cluster.
set -Eeuo pipefail
# shellcheck source=ops/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

TAG=""
GIT_SHA_ARG="${GIT_SHA:-}"
AUTO_ROLLBACK=true
TIMEOUT="180s"

usage() {
  cat <<USAGE
Usage: $(basename "$0") <tag> [--git-sha SHA] [--no-auto-rollback] [-h]

  <tag>   git SHA (7 chars) or semver (v1.2.3) that exists in ECR $ECR_REPO.
          "latest" is refused: every deploy must be traceable and reversible.

Steps: verify tag in ECR, refresh ECR pull secret, apply config/service/HPA,
render deploy/app-deployment.yaml, record change-cause, wait for rollout ($TIMEOUT).
On a failed rollout the previous ReplicaSet is restored (unless --no-auto-rollback).

Exit codes: 0 deployed, 1 deploy failed (rolled back), 2 usage/prerequisite error.
USAGE
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --git-sha) GIT_SHA_ARG="${2:-}"; shift 2 ;;
    --no-auto-rollback) AUTO_ROLLBACK=false; shift ;;
    -h | --help) usage; exit 0 ;;
    -*) usage >&2; exit 2 ;;
    *) [[ -z "$TAG" ]] || { usage >&2; exit 2; }; TAG="$1"; shift ;;
  esac
done

[[ -n "$TAG" ]] || { usage >&2; exit 2; }
[[ "$TAG" != "latest" ]] || die 2 "refusing to deploy 'latest': use a SHA or semver tag"
[[ "$TAG" =~ ^([0-9a-f]{7}|v[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.]+)?)$ ]] ||
  die 2 "tag '$TAG' is neither a 7-char git SHA nor semver vX.Y.Z"
require aws kubectl sed

if [[ -z "$GIT_SHA_ARG" ]]; then
  if [[ "$TAG" =~ ^[0-9a-f]{7}$ ]]; then
    GIT_SHA_ARG="$TAG"
  else
    GIT_SHA_ARG="$(git -C "$REPO_ROOT" rev-parse --short=7 "${TAG}^{commit}" 2>/dev/null || echo unknown)"
  fi
fi

ecr_tag_exists "$TAG" || die 1 "image tag '$TAG' not found in ECR repository $ECR_REPO"
IMAGE="$(ecr_registry)/${ECR_REPO}:${TAG}"
log "deploying $IMAGE (git sha $GIT_SHA_ARG) to namespace $NAMESPACE"

ensure_ecr_secret
render_manifest "$REPO_ROOT/k8s/20-config.yaml" | kubectl apply -f -
kubectl apply -f "$REPO_ROOT/k8s/40-app.yaml"
[[ -f "$REPO_ROOT/ops/backup.sh" ]] && apply_backup_script

sed -e "s|APP_IMAGE|${IMAGE}|g" \
  -e "s|APP_VERSION_VALUE|${TAG}|g" \
  -e "s|GIT_SHA_VALUE|${GIT_SHA_ARG}|g" \
  "$REPO_ROOT/deploy/app-deployment.yaml" | kubectl apply -f -

kc annotate deployment/app --overwrite \
  "kubernetes.io/change-cause=deploy ${TAG} (sha ${GIT_SHA_ARG}) by ${GITHUB_ACTOR:-${USER:-unknown}} at $(date -u +%FT%TZ)"

if ! kc rollout status deployment/app --timeout="$TIMEOUT"; then
  log "rollout of $TAG did not become ready within $TIMEOUT"
  kc get pods -l app.kubernetes.io/name=app -o wide || true
  kc get events --sort-by=.lastTimestamp | tail -n 20 || true
  if $AUTO_ROLLBACK; then
    log "rolling back to the previous revision"
    kc rollout undo deployment/app
    kc rollout status deployment/app --timeout="$TIMEOUT" || true
  fi
  exit 1
fi

kc rollout history deployment/app | tail -n 5
log "deployed $TAG successfully"
