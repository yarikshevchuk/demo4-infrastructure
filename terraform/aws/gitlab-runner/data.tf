data "terraform_remote_state" "vpc" {
  backend = "s3"

  config = {
    bucket = "demo4-cinemabooking-tfstate-eu-central-1"
    key    = "aws/network/terraform.tfstate"
    region = var.region
  }
}

data "terraform_remote_state" "gitlab" {
  backend = "s3"

  config = {
    bucket = "demo4-cinemabooking-tfstate-eu-central-1"
    key    = "aws/gitlab/terraform.tfstate"
    region = var.region
  }
}

data "aws_ami" "ubuntu" {
  most_recent = true
  owners      = ["099720109477"] # Canonical

  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd/ubuntu-jammy-22.04-amd64-server-*"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}

data "aws_caller_identity" "current" {}
