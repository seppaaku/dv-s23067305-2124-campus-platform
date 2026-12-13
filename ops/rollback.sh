#!/usr/bin/env bash
# Roll the app back: to the previous ReplicaSet, or to a specific image tag.
set -Eeuo pipefail
# shellcheck source=ops/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

usage() {
  cat <<USAGE
Usage: $(basename "$0") [tag] [-h]

  (no tag)  kubectl rollout undo deployment/app (previous revision)
  <tag>     redeploy that immutable ECR tag via ops/deploy.sh

Exit codes: 0 rolled back, 1 rollback failed, 2 usage error.
USAGE
}

case "${1:-}" in
  -h | --help) usage; exit 0 ;;
esac
[[ $# -le 1 ]] || { usage >&2; exit 2; }
require kubectl

if [[ -n "${1:-}" ]]; then
  log "rolling back by redeploying tag $1"
  exec "$REPO_ROOT/ops/deploy.sh" "$1" --no-auto-rollback
fi

log "current: $(kc get deployment app -o jsonpath='{.spec.template.spec.containers[0].image}')"
kc rollout history deployment/app | tail -n 5
kc rollout undo deployment/app || die 1 "rollout undo failed (is there a previous revision?)"
kc rollout status deployment/app --timeout=180s || die 1 "rollback rollout did not complete"
log "now running: $(kc get deployment app -o jsonpath='{.spec.template.spec.containers[0].image}')"
