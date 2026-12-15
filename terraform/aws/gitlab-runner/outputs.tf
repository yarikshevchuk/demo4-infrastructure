output "manager_private_ip" {
  description = "Runner Manager private IP (SSH via the GitLab server as jump host)"
  value       = aws_instance.manager.private_ip
}

output "runner_asg_name" {
  description = "Spot runner Auto Scaling group name"
  value       = aws_autoscaling_group.runners.name
}

output "runner_sg_id" {
  description = "Runner instances security group"
  value       = aws_security_group.runner.id
}

output "runner_role_arn" {
  description = "Runner instances IAM role (no permissions; CI uses aws/gitlab-oidc)"
  value       = aws_iam_role.runner.arn
}

output "gitlab_runner_id" {
  description = "GitLab runner id"
  value       = gitlab_user_runner.this.id
}
