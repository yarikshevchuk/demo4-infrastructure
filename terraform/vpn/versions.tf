terraform {
  required_version = ">= 1.10"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
    google = {
      source  = "hashicorp/google"
      version = "~> 7.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
  }
}

provider "aws" {
  region = var.aws_region

  default_tags {
    tags = {
      Project   = "demo4-cinemabooking"
      Owner     = "Yaroslav"
      ManagedBy = "Terraform"
    }
  }
}

provider "google" {
  project = var.project_id
  region  = var.gcp_region

  default_labels = {
    project    = "demo4-cinemabooking"
    owner      = "yaroslav"
    managed-by = "terraform"
  }
}
