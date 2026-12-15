data "terraform_remote_state" "gitlab" {
  backend = "s3"

  config = {
    bucket = "demo4-cinemabooking-tfstate-eu-central-1"
    key    = "aws/gitlab/terraform.tfstate"
    region = var.region
  }
}

data "aws_ecr_repository" "app" {
  name = var.ecr_repository_name
}

locals {
  # GitLab's external_url, which is exactly the "iss" claim of its ID tokens.
  issuer_url  = data.terraform_remote_state.gitlab.outputs.gitlab_url
  issuer_host = trimprefix(local.issuer_url, "https://")
}
