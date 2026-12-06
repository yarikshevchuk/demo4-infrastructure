mock_provider "aws" {
  mock_data "aws_ami" {
    defaults = {
      id = "ami-0123456789abcdef0"
    }
  }

  mock_resource "aws_eip" {
    defaults = {
      id        = "eipalloc-0123456789abcdef0"
      public_ip = "198.51.100.7"
    }
  }
}

override_data {
  target = data.terraform_remote_state.vpc
  values = {
    outputs = {
      vpc_id             = "vpc-0123456789abcdef0"
      public_subnet_ids  = ["subnet-public-a", "subnet-public-b"]
      private_subnet_ids = ["subnet-private-a", "subnet-private-b"]
    }
  }
}

variables {
  my_ip               = "203.0.113.10"
  ssh_public_key_path = "tests/fixtures/id_test.pub"
}

run "instance" {
  assert {
    condition     = aws_instance.gitlab_server.instance_type == "t3.large"
    error_message = "Instance type must default to t3.large."
  }

  assert {
    condition     = aws_instance.gitlab_server.ami == "ami-0123456789abcdef0"
    error_message = "Instance must use the Ubuntu AMI from the data source."
  }

  assert {
    condition     = aws_instance.gitlab_server.subnet_id == "subnet-public-a"
    error_message = "Instance must be in public_subnet_ids[0]."
  }

  assert {
    condition     = aws_instance.gitlab_server.associate_public_ip_address == true
    error_message = "Instance must get a public IP at launch (AWS reports true once the EIP is attached)."
  }

  assert {
    condition = (
      aws_instance.gitlab_server.metadata_options[0].http_endpoint == "enabled" &&
      aws_instance.gitlab_server.metadata_options[0].http_tokens == "required"
    )
    error_message = "IMDS must be enabled with IMDSv2 required."
  }

  assert {
    condition = (
      aws_instance.gitlab_server.root_block_device[0].volume_type == "gp3" &&
      aws_instance.gitlab_server.root_block_device[0].volume_size == 50 &&
      aws_instance.gitlab_server.root_block_device[0].encrypted == true &&
      aws_instance.gitlab_server.root_block_device[0].delete_on_termination == true
    )
    error_message = "Root volume must be gp3, 50 GB, encrypted, deleted with the instance."
  }

  assert {
    condition     = aws_instance.gitlab_server.key_name == aws_key_pair.gitlab_server.key_name
    error_message = "Instance must use the Terraform-managed key pair."
  }

  assert {
    condition     = contains(aws_instance.gitlab_server.vpc_security_group_ids, aws_security_group.gitlab_server.id)
    error_message = "Instance must be in the GitLab server security group."
  }

  assert {
    condition     = aws_instance.gitlab_server.tags["Name"] == "demo4-gitlab-server"
    error_message = "Name tag must be demo4-gitlab-server."
  }
}

run "ami_lookup" {
  assert {
    condition     = contains(data.aws_ami.ubuntu.owners, "099720109477")
    error_message = "AMI must be owned by Canonical."
  }

  assert {
    condition = contains(
      flatten([for f in data.aws_ami.ubuntu.filter : f.values if f.name == "name"]),
      "ubuntu/images/hvm-ssd/ubuntu-jammy-22.04-amd64-server-*"
    )
    error_message = "AMI name filter must select Ubuntu 22.04 amd64 server images."
  }

  assert {
    condition     = data.aws_ami.ubuntu.most_recent == true
    error_message = "AMI lookup must pick the newest image."
  }
}

run "user_data" {
  # Anchored with ^...$ so commented-out lines do not match.
  assert {
    condition     = can(regex("(?m)^EXTERNAL_URL=\"http://198\\.51\\.100\\.7\"$", aws_instance.gitlab_server.user_data))
    error_message = "user_data must set EXTERNAL_URL to the Elastic IP."
  }

  assert {
    condition     = can(regex("(?m)^curl -fsSL https://packages\\.gitlab\\.com/install/repositories/gitlab/gitlab-ce/script\\.deb\\.sh \\| bash$", aws_instance.gitlab_server.user_data))
    error_message = "user_data must add the GitLab CE package repository."
  }

  assert {
    condition     = can(regex("(?m)^retry env EXTERNAL_URL=\"\\$EXTERNAL_URL\" apt-get .*install -y gitlab-ce$", aws_instance.gitlab_server.user_data))
    error_message = "user_data must apt-get install gitlab-ce with EXTERNAL_URL passed in."
  }

  assert {
    condition = (
      can(regex("(?m)^  fallocate -l 4G /swapfile$", aws_instance.gitlab_server.user_data)) &&
      can(regex("(?m)^  swapon /swapfile$", aws_instance.gitlab_server.user_data))
    )
    error_message = "user_data must create and enable a 4 GB swap file."
  }

  assert {
    condition     = can(regex("(?m)^exec > >\\(tee -a /var/log/gitlab-install\\.log\\) 2>&1$", aws_instance.gitlab_server.user_data))
    error_message = "user_data must log to /var/log/gitlab-install.log."
  }
}

run "key_pair" {
  assert {
    condition     = aws_key_pair.gitlab_server.public_key == trimspace(file("tests/fixtures/id_test.pub"))
    error_message = "Key pair must use the public key from ssh_public_key_path."
  }
}

run "security_group" {
  assert {
    condition     = aws_security_group.gitlab_server.vpc_id == "vpc-0123456789abcdef0"
    error_message = "Security group must be in the network VPC."
  }

  assert {
    condition     = aws_security_group.gitlab_server.name == "demo4-gitlab-server-sg"
    error_message = "Security group name must be demo4-gitlab-server-sg."
  }

  assert {
    condition = (
      aws_vpc_security_group_ingress_rule.gitlab_http.security_group_id == aws_security_group.gitlab_server.id &&
      aws_vpc_security_group_ingress_rule.gitlab_http.ip_protocol == "tcp" &&
      aws_vpc_security_group_ingress_rule.gitlab_http.from_port == 80 &&
      aws_vpc_security_group_ingress_rule.gitlab_http.to_port == 80 &&
      aws_vpc_security_group_ingress_rule.gitlab_http.cidr_ipv4 == "0.0.0.0/0"
    )
    error_message = "HTTP ingress must be tcp/80 (single port) from 0.0.0.0/0."
  }

  assert {
    condition = (
      aws_vpc_security_group_ingress_rule.gitlab_ssh.security_group_id == aws_security_group.gitlab_server.id &&
      aws_vpc_security_group_ingress_rule.gitlab_ssh.ip_protocol == "tcp" &&
      aws_vpc_security_group_ingress_rule.gitlab_ssh.from_port == 22 &&
      aws_vpc_security_group_ingress_rule.gitlab_ssh.to_port == 22 &&
      aws_vpc_security_group_ingress_rule.gitlab_ssh.cidr_ipv4 == "203.0.113.10/32"
    )
    error_message = "SSH ingress must be tcp/22 from my_ip/32 only."
  }

  assert {
    condition = (
      aws_vpc_security_group_egress_rule.gitlab_all.security_group_id == aws_security_group.gitlab_server.id &&
      aws_vpc_security_group_egress_rule.gitlab_all.ip_protocol == "-1" &&
      aws_vpc_security_group_egress_rule.gitlab_all.cidr_ipv4 == "0.0.0.0/0"
    )
    error_message = "Egress must allow all traffic to 0.0.0.0/0."
  }
}

run "elastic_ip" {
  assert {
    condition     = aws_eip.gitlab_server.domain == "vpc"
    error_message = "Elastic IP must be a VPC EIP."
  }

  assert {
    condition = (
      aws_eip_association.gitlab_server.instance_id == aws_instance.gitlab_server.id &&
      aws_eip_association.gitlab_server.allocation_id == aws_eip.gitlab_server.id
    )
    error_message = "Elastic IP must be associated with the GitLab instance."
  }
}

run "outputs" {
  assert {
    condition     = output.gitlab_url == "http://198.51.100.7"
    error_message = "gitlab_url must be http://<EIP>."
  }

  assert {
    condition     = output.gitlab_public_ip == "198.51.100.7"
    error_message = "gitlab_public_ip must be the Elastic IP."
  }

  assert {
    condition     = output.gitlab_server_sg_id == aws_security_group.gitlab_server.id
    error_message = "gitlab_server_sg_id must be the server security group id."
  }

  assert {
    condition     = output.gitlab_instance_id == aws_instance.gitlab_server.id
    error_message = "gitlab_instance_id must be the instance id."
  }
}

run "key_name_output" {
  assert {
    condition = (
      output.gitlab_key_name == aws_key_pair.gitlab_server.key_name &&
      output.gitlab_key_name == "demo4-gitlab-server"
    )
    error_message = "gitlab_key_name must be the server key pair name (demo4-gitlab-server)."
  }
}

run "rejects_invalid_my_ip" {
  command = plan

  variables {
    my_ip = "not-an-ip"
  }

  expect_failures = [var.my_ip]
}

run "rejects_cidr_as_my_ip" {
  command = plan

  variables {
    my_ip = "0.0.0.0/0"
  }

  expect_failures = [var.my_ip]
}

run "rejects_zero_ip_as_my_ip" {
  command = plan

  variables {
    my_ip = "0.0.0.0"
  }

  expect_failures = [var.my_ip]
}
