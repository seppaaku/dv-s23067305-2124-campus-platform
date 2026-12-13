data "aws_caller_identity" "current" {}

locals {
  account_id = data.aws_caller_identity.current.account_id
  # Created by infra/bootstrap-state.sh (same naming convention).
  backups_bucket = "${var.prefix}-backups-${local.account_id}"
  uploads_bucket = "${var.prefix}-uploads-${local.account_id}"
}

module "network" {
  source = "../../modules/network"

  prefix              = var.prefix
  vpc_cidr            = var.vpc_cidr
  public_subnet_cidr  = var.public_subnet_cidr
  private_subnet_cidr = var.private_subnet_cidr
  availability_zone   = var.availability_zone
}

module "registry" {
  source = "../../modules/registry"

  repository_name = "${var.prefix}/app"
  keep_images     = var.ecr_keep_images
}

module "storage" {
  source = "../../modules/storage"

  backups_bucket_name   = local.backups_bucket
  uploads_bucket_name   = local.uploads_bucket
  backup_retention_days = var.backup_retention_days
}

module "secrets" {
  source = "../../modules/secrets"

  secret_name         = "${var.prefix}/app"
  password_min_length = var.password_min_length
}

module "compute" {
  source = "../../modules/compute"

  prefix            = var.prefix
  region            = var.region
  subnet_id         = module.network.public_subnet_id
  security_group_id = module.network.node_security_group_id
  instance_type     = var.instance_type
  root_volume_size  = var.root_volume_size
  instance_profile  = var.instance_profile
  ecr_registry      = module.registry.registry
  k3s_version       = var.k3s_version
  helm_version      = var.helm_version

  # The secret must exist before ESO on the node tries to read it.
  depends_on = [module.secrets]
}
