output "public_ip" {
  description = "Elastic IP of the k3s node."
  value       = module.compute.public_ip
}

output "app_url" {
  value = "http://${module.compute.public_ip}/"
}

output "grafana_url" {
  value = "http://${module.compute.public_ip}/grafana/"
}

output "ecr_url" {
  value = module.registry.repository_url
}

output "instance_id" {
  description = "Use with: aws ssm start-session --target <id>"
  value       = module.compute.instance_id
}

output "backups_bucket" {
  value = module.storage.backups_bucket
}

output "uploads_bucket" {
  value = module.storage.uploads_bucket
}

output "secret_name" {
  value = module.secrets.secret_name
}

output "vpc_id" {
  value = module.network.vpc_id
}
