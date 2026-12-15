output "ci_role_arn" {
  description = "Must match AWS_ROLE_ARN in .gitlab-ci.yml"
  value       = aws_iam_role.ci_ecr_push.arn
}

output "oidc_audience" {
  description = "Value for id_tokens.<NAME>.aud in .gitlab-ci.yml"
  value       = var.audience
}

output "oidc_provider_arn" {
  description = "IAM OIDC provider for the GitLab issuer"
  value       = aws_iam_openid_connect_provider.gitlab.arn
}

output "ecr_repository_url" {
  description = "Image URL without tag"
  value       = data.aws_ecr_repository.app.repository_url
}
