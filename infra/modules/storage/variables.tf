variable "backups_bucket_name" {
  description = "Backups bucket created by infra/bootstrap-state.sh."
  type        = string
}

variable "uploads_bucket_name" {
  description = "Attachments bucket created by infra/bootstrap-state.sh."
  type        = string
}

variable "backup_retention_days" {
  description = "Days a backup object (and its old versions) is kept."
  type        = number
  default     = 14
}
