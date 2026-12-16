terraform {
  required_version = ">= 1.5.0"
  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 6.0"
    }
  }

  backend "gcs" {
    bucket = "demo4-cinemabooking-tfstate-gcp"
    prefix = "dr-test/terraform"
  }
}
