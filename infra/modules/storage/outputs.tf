output "backups_bucket" {
  value = data.aws_s3_bucket.backups.id
}

output "uploads_bucket" {
  value = data.aws_s3_bucket.uploads.id
}
