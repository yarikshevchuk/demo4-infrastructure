data "terraform_remote_state" "network" {
  backend = "gcs"
  config = {
    bucket = "demo4-cinemabooking-tfstate-gcp"
    prefix = "demo4/gcp/network"
  }
}

resource "google_project_service" "apis" {
  for_each = toset([
    "alloydb.googleapis.com",
    "secretmanager.googleapis.com",
    "servicenetworking.googleapis.com"
  ])

  project            = var.project_id
  service            = each.key
  disable_on_destroy = false
}

resource "google_compute_firewall" "allow_gke_to_alloydb" {
  name      = "${var.prefix}-allow-gke-to-alloydb"
  network   = data.terraform_remote_state.network.outputs.network_id
  direction = "EGRESS"
  priority  = 1000

  target_service_accounts = var.gke_node_service_accounts

  destination_ranges = [
    data.terraform_remote_state.network.outputs.psa_cidr
  ]

  allow {
    protocol = "tcp"
    ports    = ["5432"]
  }
}

resource "google_compute_firewall" "deny_all_to_alloydb" {
  name      = "${var.prefix}-deny-all-to-alloydb"
  network   = data.terraform_remote_state.network.outputs.network_id
  direction = "EGRESS"
  priority  = 1100

  destination_ranges = [
    data.terraform_remote_state.network.outputs.psa_cidr
  ]

  deny {
    protocol = "all"
  }
}

resource "google_alloydb_cluster" "main" {
  cluster_id          = "${var.prefix}-alloydb-cluster-restored"
  location            = var.region
  deletion_protection = false

  network_config {
    network            = data.terraform_remote_state.network.outputs.network_id
    allocated_ip_range = data.terraform_remote_state.network.outputs.psa_range_name
  }

  automated_backup_policy {
    location      = var.region
    backup_window = "3600s"
    enabled       = true

    weekly_schedule {
      days_of_week = ["MONDAY", "TUESDAY", "WEDNESDAY", "THURSDAY", "FRIDAY", "SATURDAY", "SUNDAY"]
      start_times {
        hours   = 2
        minutes = 0
      }
    }

    quantity_based_retention {
      count = 7
    }
  }

  lifecycle {
    ignore_changes = [initial_user]
  }

  depends_on = [google_project_service.apis]
}

resource "google_alloydb_instance" "primary" {
  cluster           = google_alloydb_cluster.main.name
  instance_id       = "${var.prefix}-alloydb-primary"
  instance_type     = "PRIMARY"
  availability_type = "ZONAL"

  machine_config {
    cpu_count = 2
  }
}

locals {
  all_secret_keys = toset([
    "alloydb-host",
    "alloydb-port",
    "alloydb-name",
    "alloydb-user",
    "alloydb-password",
    "alloydb-jdbc-url"
  ])

  non_sensitive_secrets = {
    "alloydb-host"     = google_alloydb_instance.primary.ip_address
    "alloydb-port"     = "5432"
    "alloydb-name"     = var.db_name
    "alloydb-user"     = var.db_user
    "alloydb-jdbc-url" = "jdbc:postgresql://${google_alloydb_instance.primary.ip_address}:5432/${var.db_name}"
  }
}

resource "google_secret_manager_secret" "db" {
  for_each  = local.all_secret_keys
  secret_id = "${var.prefix}-${each.key}"

  replication {
    auto {}
  }

  depends_on = [google_project_service.apis]
}

resource "google_secret_manager_secret_version" "db" {
  for_each    = local.non_sensitive_secrets
  secret      = google_secret_manager_secret.db[each.key].id
  secret_data = each.value
}