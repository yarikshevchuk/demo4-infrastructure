resource "google_compute_network" "main" {
  name                    = "${var.prefix}-vpc"
  auto_create_subnetworks = false
  routing_mode            = "REGIONAL"
}

# Subnet

resource "google_compute_subnetwork" "gke" {
  name                     = "${var.prefix}-gke-subnet"
  network                  = google_compute_network.main.id
  region                   = var.region
  ip_cidr_range            = var.subnet_cidr
  private_ip_google_access = true

  secondary_ip_range {
    range_name    = "${var.prefix}-pods"
    ip_cidr_range = var.pods_cidr
  }

  secondary_ip_range {
    range_name    = "${var.prefix}-services"
    ip_cidr_range = var.services_cidr
  }
}

# Cloud NAT

resource "google_compute_router" "nat" {
  name    = "${var.prefix}-nat-router"
  network = google_compute_network.main.id
  region  = var.region
}

resource "google_compute_router_nat" "this" {
  name                               = "${var.prefix}-nat"
  router                             = google_compute_router.nat.name
  region                             = var.region
  nat_ip_allocate_option             = "AUTO_ONLY"
  source_subnetwork_ip_ranges_to_nat = "ALL_SUBNETWORKS_ALL_IP_RANGES"

  log_config {
    enable = true
    filter = "ERRORS_ONLY"
  }
}

# Private Service Access (AlloyDB)

resource "google_compute_global_address" "psa" {
  name          = "${var.prefix}-psa-range"
  network       = google_compute_network.main.id
  purpose       = "VPC_PEERING"
  address_type  = "INTERNAL"
  address       = split("/", var.psa_cidr)[0]
  prefix_length = tonumber(split("/", var.psa_cidr)[1])
}

resource "google_service_networking_connection" "psa" {
  network                 = google_compute_network.main.id
  service                 = "servicenetworking.googleapis.com"
  reserved_peering_ranges = [google_compute_global_address.psa.name]
}

# HA VPN Gateway

resource "google_compute_ha_vpn_gateway" "main" {
  name    = "${var.prefix}-ha-vpn-gw"
  network = google_compute_network.main.id
  region  = var.region
}

resource "google_compute_router" "vpn" {
  name    = "${var.prefix}-vpn-router"
  network = google_compute_network.main.id
  region  = var.region

  bgp {
    asn               = var.gcp_asn
    advertise_mode    = "CUSTOM"
    advertised_groups = ["ALL_SUBNETS"]

    advertised_ip_ranges {
      range       = var.gke_master_cidr
      description = "GKE control plane"
    }
  }
}
