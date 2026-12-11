resource "aws_security_group" "gitlab_server" {
  name        = "${var.prefix}-gitlab-server-sg"
  description = "GitLab server: HTTP from anywhere, SSH from the admin IP"
  vpc_id      = data.terraform_remote_state.vpc.outputs.vpc_id

  tags = {
    Name = "${var.prefix}-gitlab-server-sg"
  }
}

resource "aws_vpc_security_group_ingress_rule" "gitlab_http" {
  security_group_id = aws_security_group.gitlab_server.id
  description       = "HTTP to GitLab"
  ip_protocol       = "tcp"
  from_port         = 80
  to_port           = 80
  cidr_ipv4         = "0.0.0.0/0"
}

resource "aws_vpc_security_group_ingress_rule" "gitlab_ssh" {
  security_group_id = aws_security_group.gitlab_server.id
  description       = "SSH from the admin IP"
  ip_protocol       = "tcp"
  from_port         = 22
  to_port           = 22
  cidr_ipv4         = "${var.my_ip}/32"
}

resource "aws_vpc_security_group_egress_rule" "gitlab_all" {
  security_group_id = aws_security_group.gitlab_server.id
  description       = "All outbound traffic"
  ip_protocol       = "-1"
  cidr_ipv4         = "0.0.0.0/0"
}

resource "aws_vpc_security_group_ingress_rule" "gitlab_https" {
  security_group_id = aws_security_group.gitlab_server.id
  description       = "HTTPS to GitLab"
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
  cidr_ipv4         = "0.0.0.0/0"
}
