terraform {
  required_version = ">= 1.5"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = ">= 6.0"
    }
  }

  backend "gcs" {
    bucket = "demo4-cinemabooking-tfstate-gcp"
    prefix = "gke"
  }
}

provider "google" {
  project = var.project_id
  region  = var.region
}
