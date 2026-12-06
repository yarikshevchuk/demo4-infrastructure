terraform {
  backend "s3" {
    bucket       = "demo4-cinemabooking-tfstate-eu-central-1"
    key          = "aws/gitlab-runner/terraform.tfstate"
    region       = "eu-central-1"
    encrypt      = true
    use_lockfile = true
  }
}
