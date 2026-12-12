resource "aws_security_group" "manager" {
  name        = "${var.prefix}-gitlab-manager-sg"
  description = "GitLab runner Manager: SSH from the GitLab server (jump host)"
  vpc_id      = data.terraform_remote_state.vpc.outputs.vpc_id

  tags = {
    Name = "${var.prefix}-gitlab-manager-sg"
  }
}

resource "aws_vpc_security_group_ingress_rule" "manager_ssh" {
  security_group_id            = aws_security_group.manager.id
  description                  = "SSH from the GitLab server SG"
  ip_protocol                  = "tcp"
  from_port                    = 22
  to_port                      = 22
  referenced_security_group_id = data.terraform_remote_state.gitlab.outputs.gitlab_server_sg_id
}

resource "aws_vpc_security_group_egress_rule" "manager_all" {
  security_group_id = aws_security_group.manager.id
  description       = "All outbound traffic"
  ip_protocol       = "-1"
  cidr_ipv4         = "0.0.0.0/0"
}

resource "aws_security_group" "runner" {
  name        = "${var.prefix}-gitlab-runner-sg"
  description = "GitLab Spot runners: SSH from the Manager only"
  vpc_id      = data.terraform_remote_state.vpc.outputs.vpc_id

  tags = {
    Name = "${var.prefix}-gitlab-runner-sg"
  }
}

# The Manager reaches runners over SSH (fleeting connector, internal address).
resource "aws_vpc_security_group_ingress_rule" "runner_ssh" {
  security_group_id            = aws_security_group.runner.id
  description                  = "SSH from the Manager SG"
  ip_protocol                  = "tcp"
  from_port                    = 22
  to_port                      = 22
  referenced_security_group_id = aws_security_group.manager.id
}

resource "aws_vpc_security_group_egress_rule" "runner_all" {
  security_group_id = aws_security_group.runner.id
  description       = "All outbound traffic"
  ip_protocol       = "-1"
  cidr_ipv4         = "0.0.0.0/0"
}
