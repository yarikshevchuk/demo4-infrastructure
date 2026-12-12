terraform {
  required_version = ">= 1.10"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
    gitlab = {
      source  = "gitlabhq/gitlab"
      version = "~> 19.0"
    }
  }
}

provider "aws" {
  region = var.region

  default_tags {
    tags = {
      Project   = "demo4-cinemabooking"
      Owner     = "Arsen"
      ManagedBy = "Terraform"
    }
  }
}

provider "gitlab" {
  base_url = "${data.terraform_remote_state.gitlab.outputs.gitlab_url}/api/v4/"
  token    = var.gitlab_token
}
