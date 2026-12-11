resource "gitlab_user_runner" "this" {
  runner_type = "instance_type"
  description = "${var.prefix}-spot-runner"
  tag_list    = ["aws", "docker", "spot"]
  untagged    = true
}

# The Manager reads the token from here at boot; it is never rendered into
# user_data. It still sits in state (encrypted S3 backend).
resource "aws_ssm_parameter" "runner_token" {
  name        = "/${var.prefix}/gitlab/runner-token"
  description = "GitLab runner authentication token (glrt-...)"
  type        = "SecureString" # AWS-managed key (alias/aws/ssm)
  value       = gitlab_user_runner.this.token
}
