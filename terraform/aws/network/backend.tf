terraform {
  backend "s3" {
    bucket       = "demo4-cinemabooking-tfstate"
    key          = "aws/network/terraform.tfstate"
    region       = "eu-central-1"
    encrypt      = true
    use_lockfile = true
  }
}