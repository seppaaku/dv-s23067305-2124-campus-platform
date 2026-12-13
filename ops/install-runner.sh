#!/usr/bin/env bash
# Installs a GitHub Actions self-hosted runner on the k3s node as a systemd
# service (label: k3s). It deploys with the node's LabInstanceProfile, so no
# AWS keys or OIDC role are needed (neither exists in Learner Lab).
set -Eeuo pipefail

RUNNER_VERSION="${RUNNER_VERSION:-2.338.2}"
RUNNER_DIR="${RUNNER_DIR:-$HOME/actions-runner}"
RUNNER_NAME="${RUNNER_NAME:-dv-s23067305-2124-k3s}"
LABELS="k3s"
REPO_URL="${REPO_URL:-}"
TOKEN="${RUNNER_TOKEN:-}"

usage() {
  cat <<USAGE
Usage: $(basename "$0") -u https://github.com/<owner>/<repo> [-t token] [-n name] [-h]

  -u URL    repository URL
  -t TOKEN  registration token (or env RUNNER_TOKEN); get one with:
            gh api -X POST repos/<owner>/<repo>/actions/runners/registration-token --jq .token
  -n NAME   runner name (default $RUNNER_NAME)

Runs as the current user (ubuntu), needs sudo for the systemd service.
Exit codes: 0 installed, 1 install failed, 2 usage error.
USAGE
}

while getopts ":u:t:n:h" opt; do
  case "$opt" in
    u) REPO_URL="$OPTARG" ;;
    t) TOKEN="$OPTARG" ;;
    n) RUNNER_NAME="$OPTARG" ;;
    h) usage; exit 0 ;;
    *) usage >&2; exit 2 ;;
  esac
done
[[ -n "$REPO_URL" && -n "$TOKEN" ]] || { usage >&2; exit 2; }
[[ "$(id -u)" -ne 0 ]] || { echo "run as ubuntu, not root (the runner refuses root)" >&2; exit 2; }
for c in curl tar sudo docker kubectl aws; do
  command -v "$c" >/dev/null || { echo "missing command: $c" >&2; exit 2; }
done

mkdir -p "$RUNNER_DIR"
cd "$RUNNER_DIR"
if [[ ! -x ./config.sh ]]; then
  archive="actions-runner-linux-x64-${RUNNER_VERSION}.tar.gz"
  curl -fsSL -o "$archive" \
    "https://github.com/actions/runner/releases/download/v${RUNNER_VERSION}/${archive}" || exit 1
  tar xzf "$archive"
  rm -f "$archive"
fi

# Environment for jobs: kubeconfig + region; read by the runner service.
cat >.env <<ENV
KUBECONFIG=$HOME/.kube/config
AWS_REGION=us-east-1
AWS_DEFAULT_REGION=us-east-1
LANG=C.UTF-8
ENV

./config.sh --unattended --replace \
  --url "$REPO_URL" --token "$TOKEN" \
  --name "$RUNNER_NAME" --labels "$LABELS" --work _work || exit 1

sudo ./svc.sh install "$(id -un)" || exit 1
sudo ./svc.sh start || exit 1
sudo ./svc.sh status | head -n 5
echo "runner '$RUNNER_NAME' installed with labels: self-hosted, Linux, X64, $LABELS"
