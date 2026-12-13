#!/usr/bin/env bash
# shellcheck disable=SC2317 # predicate functions are called indirectly through check()
# Run ON the VM (SSM session) after first boot: verifies what user_data set up.
set -Eeuo pipefail

usage() {
  cat <<USAGE
Usage: $(basename "$0") [-h]

Checks: user_data finished, k3s active + node Ready, docker, helm, aws CLI,
instance role (no static keys), IMDSv2 enforced, sshd disabled, ECR refresh timer.
Exit codes: 0 all good, 1 a check failed, 2 usage error.
USAGE
}
case "${1:-}" in
  -h | --help) usage; exit 0 ;;
  "") ;;
  *) usage >&2; exit 2 ;;
esac

FAILED=0
check() {
  local desc="$1"
  shift
  if "$@" >/dev/null 2>&1; then
    printf '  [ OK ] %s\n' "$desc"
  else
    printf '  [FAIL] %s\n' "$desc"
    FAILED=1
  fi
}
# shellcheck disable=SC2329 # invoked indirectly through check()
no_static_keys() {
  [[ -z "${AWS_ACCESS_KEY_ID:-}" ]] && ! grep -qs aws_access_key_id "$HOME/.aws/credentials" /root/.aws/credentials
}
# shellcheck disable=SC2329 # invoked indirectly through check()
imdsv1_blocked() {
  # without a token IMDS must answer 401 when IMDSv2 is required
  [[ "$(curl -s -o /dev/null -w '%{http_code}' --max-time 2 http://169.254.169.254/latest/meta-data/)" == "401" ]]
}
# shellcheck disable=SC2329 # invoked indirectly through check()
lab_role() { aws sts get-caller-identity --query Arn --output text | grep -q 'assumed-role/LabRole/'; }
# shellcheck disable=SC2329 # invoked indirectly through check()
ssh_off() { ! systemctl is-active --quiet ssh.service && ! systemctl is-active --quiet ssh.socket; }

echo "VM bootstrap check ($(hostname), $(date -u +%FT%TZ))"
check "user_data finished (/var/lib/bootstrap.done)" test -f /var/lib/bootstrap.done
check "k3s service active" systemctl is-active --quiet k3s
check "k3s enabled at boot" systemctl is-enabled --quiet k3s
check "node Ready" sh -c "kubectl get nodes --no-headers | grep -q ' Ready'"
check "docker active" systemctl is-active --quiet docker
check "helm installed" helm version --short
check "aws CLI v2 installed" sh -c "aws --version | grep -q aws-cli/2"
check "credentials = LabRole instance profile" lab_role
check "no static AWS keys on disk/env" no_static_keys
check "IMDSv1 blocked (IMDSv2 required)" imdsv1_blocked
check "sshd disabled" ssh_off
check "ecr-refresh.timer active" systemctl is-active --quiet ecr-refresh.timer

echo
aws sts get-caller-identity --output table 2>/dev/null || true
tail -n 3 /var/log/bootstrap.log 2>/dev/null || true
exit "$FAILED"
