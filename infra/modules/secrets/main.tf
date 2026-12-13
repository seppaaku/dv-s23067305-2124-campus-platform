# All runtime secrets are generated here and stored as ONE JSON secret in AWS
# Secrets Manager. External Secrets Operator syncs them into Kubernetes.
# Every generated password satisfies the variant policy (>= 14 chars, symbol
# required) and the MySQL validate_password MEDIUM policy.

locals {
  password_length = max(var.password_min_length, 24)
  # Symbols that are safe inside URLs (DB_URL is URL-encoded by the app anyway),
  # shell single quotes and SQL string literals: no quotes, $, \, /, @, &, `.
  safe_special = "!#%*+-=?^_~"
  mysql_users  = ["root", "admin", "app_rw", "app_ro", "exporter"]
}

resource "random_password" "mysql" {
  for_each = toset(local.mysql_users)

  length           = local.password_length
  special          = true
  override_special = local.safe_special
  min_special      = 2
  min_upper        = 2
  min_lower        = 2
  min_numeric      = 2
}

resource "random_password" "secret_key" {
  length           = 48
  special          = true
  override_special = local.safe_special
  min_special      = 2
}

resource "random_password" "grafana" {
  length           = local.password_length
  special          = true
  override_special = local.safe_special
  min_special      = 2
  min_upper        = 2
  min_lower        = 2
  min_numeric      = 2
}

resource "aws_secretsmanager_secret" "app" {
  name        = var.secret_name
  description = "Runtime secrets for ${var.secret_name} (synced to k8s by ESO)"
  # Learner Lab: allow immediate delete + re-create on destroy/apply cycles.
  recovery_window_in_days = 0
}

resource "aws_secretsmanager_secret_version" "app" {
  secret_id = aws_secretsmanager_secret.app.id
  secret_string = jsonencode({
    mysql_root_password     = random_password.mysql["root"].result
    mysql_admin_password    = random_password.mysql["admin"].result
    mysql_app_rw_password   = random_password.mysql["app_rw"].result
    mysql_app_ro_password   = random_password.mysql["app_ro"].result
    mysql_exporter_password = random_password.mysql["exporter"].result
    secret_key              = random_password.secret_key.result
    grafana_admin_password  = random_password.grafana.result
  })

  lifecycle {
    # ops/rotate-secret.sh changes values in Secrets Manager directly; a later
    # `terraform apply` must not revert a rotation.
    ignore_changes = [secret_string]
  }
}
