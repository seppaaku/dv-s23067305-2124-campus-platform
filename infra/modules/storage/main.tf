# The buckets themselves are created by infra/bootstrap-state.sh: the Learner Lab
# SCP denies s3:GetBucketObjectLockConfiguration, which the aws_s3_bucket
# resource needs on every refresh. Terraform only reads them (data sources) and
# owns the backup retention policy.

data "aws_s3_bucket" "backups" {
  bucket = var.backups_bucket_name
}

data "aws_s3_bucket" "uploads" {
  bucket = var.uploads_bucket_name
}

resource "aws_s3_bucket_lifecycle_configuration" "backups" {
  bucket = data.aws_s3_bucket.backups.id

  rule {
    id     = "expire-mysql-backups-${var.backup_retention_days}d"
    status = "Enabled"

    filter {
      prefix = "mysql/"
    }

    expiration {
      days = var.backup_retention_days
    }

    noncurrent_version_expiration {
      noncurrent_days = var.backup_retention_days
    }

    abort_incomplete_multipart_upload {
      days_after_initiation = 1
    }
  }
}
