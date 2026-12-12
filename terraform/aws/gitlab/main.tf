locals {
  # sslip.io resolves 3-64-115-190.sslip.io to 3.64.115.190, so Let's Encrypt can issue a certificate
  gitlab_domain = "${replace(aws_eip.gitlab_server.public_ip, ".", "-")}.sslip.io"
  gitlab_url    = var.enable_https ? "https://${local.gitlab_domain}" : "http://${aws_eip.gitlab_server.public_ip}"
}

resource "aws_key_pair" "gitlab_server" {
  key_name   = "${var.prefix}-gitlab-server"
  public_key = trimspace(file(pathexpand(var.ssh_public_key_path)))
}

# Created before the instance so user_data can embed its address.
resource "aws_eip" "gitlab_server" {
  domain = "vpc"

  tags = {
    Name = "${var.prefix}-gitlab-server-eip"
  }
}

resource "aws_instance" "gitlab_server" {
  ami                         = data.aws_ami.ubuntu.id
  instance_type               = var.instance_type
  subnet_id                   = data.terraform_remote_state.vpc.outputs.public_subnet_ids[0]
  vpc_security_group_ids      = [aws_security_group.gitlab_server.id]
  key_name                    = aws_key_pair.gitlab_server.key_name
  associate_public_ip_address = true

  user_data = templatefile("${path.module}/templates/gitlab_user_data.sh.tftpl", {
    external_url = local.gitlab_url
  })

  metadata_options {
    http_endpoint = "enabled"
    http_tokens   = "required"
  }

  root_block_device {
    volume_type           = "gp3"
    volume_size           = var.root_volume_size
    encrypted             = true
    delete_on_termination = true
  }

  tags = {
    Name = "${var.prefix}-gitlab-server"
  }

  lifecycle {
    # Changes here would replace or restart the instance and risk GitLab data.
    ignore_changes = [ami, subnet_id, user_data]
  }
}

resource "aws_eip_association" "gitlab_server" {
  instance_id   = aws_instance.gitlab_server.id
  allocation_id = aws_eip.gitlab_server.id
}
