output "repository_name" {
  value       = aws_ecr_repository.app.name
  description = "ECR repository name"
}

output "repository_url" {
  value       = aws_ecr_repository.app.repository_url
  description = "Full image URL without tag (used in CI and Helm values)"
}

output "repository_arn" {
  value       = aws_ecr_repository.app.arn
  description = "Repository ARN (for IAM policies)"
}
