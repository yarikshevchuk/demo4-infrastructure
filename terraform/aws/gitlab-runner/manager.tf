resource "aws_instance" "manager" {
  ami                         = data.aws_ami.ubuntu.id
  instance_type               = var.manager_instance_type
  subnet_id                   = data.terraform_remote_state.vpc.outputs.private_subnet_ids[0]
  vpc_security_group_ids      = [aws_security_group.manager.id]
  iam_instance_profile        = aws_iam_instance_profile.manager.name
  key_name                    = data.terraform_remote_state.gitlab.outputs.gitlab_key_name
  associate_public_ip_address = false

  # Plain text (not base64): the provider encodes it; tests regex it.
  user_data = templatefile("${path.module}/templates/manager_user_data.sh.tftpl", {
    gitlab_url         = data.terraform_remote_state.gitlab.outputs.gitlab_url
    region             = var.region
    asg_name           = aws_autoscaling_group.runners.name
    token_parameter    = aws_ssm_parameter.runner_token.name
    max_instances      = var.runner_max_instances
    runner_description = gitlab_user_runner.this.description
  })
  # cloud-init runs user_data only once: a config change must rebuild the
  # Manager. It is stateless (token in SSM), so replacing it is safe.
  user_data_replace_on_change = true

  metadata_options {
    http_endpoint = "enabled"
    http_tokens   = "required"
  }

  root_block_device {
    volume_type           = "gp3"
    volume_size           = 20 # 8 GB default is tight: runner + helper images + snap
    encrypted             = true
    delete_on_termination = true
  }

  tags = {
    Name = "${var.prefix}-gitlab-manager"
  }

  # The profile alone is not enough: user_data calls ssm:GetParameter on
  # first boot, so the inline policy must exist before the instance does.
  depends_on = [aws_iam_role_policy.manager]

  lifecycle {
    # aws_ami uses most_recent: every new Canonical build would otherwise
    # replace the Manager (and kill running jobs). Rebuild on purpose instead.
    ignore_changes = [ami]
    # A re-created runner puts a new token in SSM, but the Manager read the
    # old one once at boot (user_data unchanged): rebuild it to pick it up.
    replace_triggered_by = [gitlab_user_runner.this.id]
  }
}
