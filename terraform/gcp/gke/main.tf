# ---------------------------------------------------------------
# GKE cluster for demo 4 (owner: Yuliana)
# Depends on: VPC + subnet with secondary ranges + Cloud NAT (Yaroslav)
# ---------------------------------------------------------------

data "google_compute_network" "vpc" {
  name = var.network_name
}

data "google_compute_subnetwork" "subnet" {
  name   = var.subnet_name
  region = var.region
}

# Dedicated, minimal service account for nodes (instead of default compute SA with Editor)
resource "google_service_account" "nodes" {
  account_id   = "gke-nodes"
  display_name = "GKE node service account (demo 4)"
}

resource "google_project_iam_member" "nodes" {
  for_each = toset([
    "roles/logging.logWriter",
    "roles/monitoring.metricWriter",
    "roles/monitoring.viewer",
    "roles/stackdriver.resourceMetadata.writer",
    "roles/artifactregistry.reader",
  ])
  project = var.project_id
  role    = each.value
  member  = "serviceAccount:${google_service_account.nodes.email}"
}

resource "google_container_cluster" "main" {
  name     = var.cluster_name
  location = var.zone

  network    = data.google_compute_network.vpc.id
  subnetwork = data.google_compute_subnetwork.subnet.id

  # We manage node pools separately
  remove_default_node_pool = true
  initial_node_count       = 1

  # Allow `terraform destroy` after the demo
  deletion_protection = false

  release_channel {
    channel = "REGULAR"
  }

  networking_mode = "VPC_NATIVE"
  ip_allocation_policy {
    cluster_secondary_range_name  = var.pods_range_name
    services_secondary_range_name = var.services_range_name
  }

  # Nodes without public IPs (outbound via Yaroslav's Cloud NAT, e.g. pulls from ECR)
  private_cluster_config {
    enable_private_nodes = true
    # false = public IP endpoint on; true = public IP endpoint off (private IP + DNS endpoint only)
    enable_private_endpoint = var.enable_private_endpoint
    master_ipv4_cidr_block  = var.master_cidr
  }

  # DNS-based endpoint (*.gke.goog): access controlled by IAM, works from anywhere.
  # Team connects with: gcloud container clusters get-credentials ... --dns-endpoint
  control_plane_endpoints_config {
    dns_endpoint_config {
      allow_external_traffic = true
    }
  }

  dynamic "master_authorized_networks_config" {
    for_each = length(var.master_authorized_networks) > 0 ? [1] : []
    content {
      # apply the list to the private IP endpoint too (AWS subnets via VPN)
      private_endpoint_enforcement_enabled = true
      dynamic "cidr_blocks" {
        for_each = var.master_authorized_networks
        content {
          cidr_block   = cidr_blocks.value.cidr
          display_name = cidr_blocks.value.name
        }
      }
    }
  }

  # Gateway API -> GKE creates the external HTTP(S) load balancer
  gateway_api_config {
    channel = "CHANNEL_STANDARD"
  }

  # Pods authenticate to GCP APIs without JSON keys
  workload_identity_config {
    workload_pool = "${var.project_id}.svc.id.goog"
  }

  addons_config {
    http_load_balancing {
      disabled = false
    }
    horizontal_pod_autoscaling {
      disabled = false
    }
  }

  logging_service    = "logging.googleapis.com/kubernetes"
  monitoring_service = "monitoring.googleapis.com/kubernetes"
}

resource "google_container_node_pool" "main" {
  name     = "main-pool"
  location = var.zone
  cluster  = google_container_cluster.main.name

  initial_node_count = var.min_nodes

  autoscaling {
    min_node_count = var.min_nodes
    max_node_count = var.max_nodes
  }

  management {
    auto_repair  = true
    auto_upgrade = true
  }

  node_config {
    machine_type    = var.machine_type
    disk_size_gb    = var.disk_size_gb
    disk_type       = "pd-balanced"
    service_account = google_service_account.nodes.email
    oauth_scopes    = ["https://www.googleapis.com/auth/cloud-platform"]

    workload_metadata_config {
      mode = "GKE_METADATA"
    }

    labels = {
      team = "uats-005"
    }
  }

  depends_on = [google_project_iam_member.nodes]
}
