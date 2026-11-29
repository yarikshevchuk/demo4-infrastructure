terraform {
  backend "gcs" {
    bucket = "demo4-cinemabooking-tfstate-gcp"
    prefix = "demo4/gcp/network"
  }
}
