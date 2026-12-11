output "gitlab_url" {
  description = "GitLab external URL"
  value       = local.gitlab_url
}

output "gitlab_public_ip" {
  description = "GitLab server Elastic IP"
  value       = aws_eip.gitlab_server.public_ip
}

output "gitlab_server_sg_id" {
  description = "GitLab server security group (source for the Manager's SSH ingress)"
  value       = aws_security_group.gitlab_server.id
}

output "gitlab_instance_id" {
  description = "GitLab server EC2 instance id"
  value       = aws_instance.gitlab_server.id
}

output "gitlab_key_name" {
  description = "GitLab server key pair (reused by the runner Manager; SSH via the server as jump host)"
  value       = aws_key_pair.gitlab_server.key_name
}

output "gitlab_secure_url" {
  description = "GitLab HTTPS URL (sslip.io)"
  value       = "https://${local.gitlab_domain}/"
}
