#!/usr/bin/env bash
# Creates the S3 buckets that Terraform must NOT create itself in AWS Learner Lab:
#   - <prefix>-tfstate-<account>  : Terraform remote state (S3 backend, use_lockfile)
#   - <prefix>-backups-<account>  : MySQL backups (lifecycle managed by Terraform)
#   - <prefix>-uploads-<account>  : application attachments (STORAGE_BACKEND=s3)
#
# Why a script: the Learner Lab SCP denies s3:GetBucketObjectLockConfiguration,
# which the aws_s3_bucket resource calls on every refresh. Terraform therefore
# only *reads* these buckets through data sources.
#
# Idempotent: safe to run again; existing buckets are only re-hardened.
set -Eeuo pipefail

PREFIX="${PREFIX:-dv-s23067305-2124}"
REGION="${AWS_REGION:-us-east-1}"

usage() {
  cat <<USAGE
Usage: $(basename "$0") [-p prefix] [-r region] [-h]

Creates (or re-hardens) the tfstate, backups and uploads S3 buckets:
versioning on, SSE AES256, all public access blocked, TLS-only policy.
Writes infra/envs/prod/backend.hcl for 'terraform init -backend-config'.

Exit codes: 0 ok, 1 AWS error, 2 usage error.
USAGE
}

while getopts ":p:r:h" opt; do
  case "$opt" in
    p) PREFIX="$OPTARG" ;;
    r) REGION="$OPTARG" ;;
    h) usage; exit 0 ;;
    *) usage >&2; exit 2 ;;
  esac
done

command -v aws >/dev/null || { echo "aws CLI v2 is required" >&2; exit 2; }

ACCOUNT_ID="$(aws sts get-caller-identity --query Account --output text)" || exit 1
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

harden_bucket() {
  local bucket="$1"
  if aws s3api head-bucket --bucket "$bucket" 2>/dev/null; then
    echo "bucket exists: $bucket"
  else
    echo "creating bucket: $bucket"
    if [[ "$REGION" == "us-east-1" ]]; then
      aws s3api create-bucket --bucket "$bucket" --region "$REGION" >/dev/null
    else
      aws s3api create-bucket --bucket "$bucket" --region "$REGION" \
        --create-bucket-configuration "LocationConstraint=$REGION" >/dev/null
    fi
    aws s3api wait bucket-exists --bucket "$bucket"
  fi

  aws s3api put-bucket-versioning --bucket "$bucket" \
    --versioning-configuration Status=Enabled
  aws s3api put-bucket-encryption --bucket "$bucket" \
    --server-side-encryption-configuration \
    '{"Rules":[{"ApplyServerSideEncryptionByDefault":{"SSEAlgorithm":"AES256"},"BucketKeyEnabled":true}]}'
  aws s3api put-public-access-block --bucket "$bucket" \
    --public-access-block-configuration \
    BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true
  aws s3api put-bucket-ownership-controls --bucket "$bucket" \
    --ownership-controls 'Rules=[{ObjectOwnership=BucketOwnerEnforced}]'
  aws s3api put-bucket-policy --bucket "$bucket" --policy "$(cat <<POLICY
{"Version":"2012-10-17","Statement":[{"Sid":"DenyInsecureTransport","Effect":"Deny","Principal":"*",
"Action":"s3:*","Resource":["arn:aws:s3:::${bucket}","arn:aws:s3:::${bucket}/*"],
"Condition":{"Bool":{"aws:SecureTransport":"false"}}}]}
POLICY
)"
  aws s3api put-bucket-tagging --bucket "$bucket" \
    --tagging "TagSet=[{Key=Project,Value=${PREFIX}},{Key=ManagedBy,Value=bootstrap-state.sh}]"
}

STATE_BUCKET="${PREFIX}-tfstate-${ACCOUNT_ID}"
for kind in tfstate backups uploads; do
  harden_bucket "${PREFIX}-${kind}-${ACCOUNT_ID}" || exit 1
done

BACKEND_FILE="${SCRIPT_DIR}/envs/prod/backend.hcl"
cat >"$BACKEND_FILE" <<HCL
bucket = "${STATE_BUCKET}"
key    = "${PREFIX}/prod/terraform.tfstate"
region = "${REGION}"
HCL

echo "OK. Wrote ${BACKEND_FILE} (gitignored). Next:"
echo "  terraform -chdir=infra/envs/prod init -backend-config=backend.hcl"
