data "terraform_remote_state" "vpc" {
  backend = "s3"

  config = {
    bucket = "demo4-cinemabooking-tfstate-eu-central-1"
    key    = "aws/network/terraform.tfstate"
    region = var.region
  }
}

