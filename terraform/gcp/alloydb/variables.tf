variable "prefix" {
  type    = string
  default = "demo4"
}

variable "project_id" {
  type = string
}

variable "region" {
  type    = string
  default = "europe-central2"
}

variable "db_name" {
  type    = string
  default = "cinemadb"
}

variable "db_user" {
  type    = string
  default = "cinema"
}

variable "gke_namespace" {
  type    = string
  default = "app"
}