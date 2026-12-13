output "repository_url" {
  value = aws_ecr_repository.app.repository_url
}

output "repository_name" {
  value = aws_ecr_repository.app.name
}

output "registry" {
  description = "Registry host (without the repository path)."
  value       = split("/", aws_ecr_repository.app.repository_url)[0]
}
