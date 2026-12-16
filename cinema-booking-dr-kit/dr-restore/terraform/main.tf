resource "google_compute_network" "dr" {
  name                    = var.network_name
  auto_create_subnetworks = false
  description             = "Isolated CinemaBooking DR network; not production."
}

resource "google_compute_subnetwork" "dr" {
  name                     = var.subnet_name
  region                   = var.region
  network                  = google_compute_network.dr.id
  ip_cidr_range            = var.subnet_cidr
  private_ip_google_access = true

  secondary_ip_range {
    range_name    = "dr-pods"
    ip_cidr_range = var.pods_cidr
  }
  secondary_ip_range {
    range_name    = "dr-services"
    ip_cidr_range = var.services_cidr
  }
}

resource "google_storage_bucket_iam_member" "velero_bucket_reader" {
  bucket = var.velero_bucket
  role   = "roles/storage.objectViewer"
  member = "serviceAccount:gke-nodes@uats-005-infra.iam.gserviceaccount.com"
}

resource "google_container_cluster" "dr" {
  name     = var.cluster_name
  location = var.zone

  network    = google_compute_network.dr.id
  subnetwork = google_compute_subnetwork.dr.id

  node_config {
    machine_type    = var.node_machine_type
    service_account = "gke-nodes@uats-005-infra.iam.gserviceaccount.com"
    oauth_scopes    = ["https://www.googleapis.com/auth/cloud-platform"]
  }

  remove_default_node_pool = true
  initial_node_count       = 1
  deletion_protection      = true

  networking_mode = "VPC_NATIVE"
  ip_allocation_policy {
    cluster_secondary_range_name  = "dr-pods"
    services_secondary_range_name = "dr-services"
  }

  workload_identity_config {
    workload_pool = "${var.project_id}.svc.id.goog"
  }

  release_channel {
    channel = "REGULAR"
  }

  lifecycle {
    prevent_destroy = true
  }
}

resource "google_container_node_pool" "dr" {
  name     = "${var.cluster_name}-pool"
  location = var.zone
  cluster  = google_container_cluster.dr.name

  autoscaling {
    min_node_count = var.min_nodes
    max_node_count = var.max_nodes
  }

  node_count = var.node_count

  node_config {
    machine_type    = var.node_machine_type
    service_account = "gke-nodes@uats-005-infra.iam.gserviceaccount.com"
    oauth_scopes    = ["https://www.googleapis.com/auth/cloud-platform"]

    workload_metadata_config {
      mode = "GKE_METADATA"
    }

    labels = {
      environment = "dr"
      project     = "cinemabooking"
    }
  }

  management {
    auto_repair  = true
    auto_upgrade = true
  }

  lifecycle {
    prevent_destroy = true
  }
}
