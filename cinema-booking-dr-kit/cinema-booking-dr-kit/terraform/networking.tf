
resource "google_compute_global_address" "dr_psa" {
  name          = "dr-psa-range"
  project       = var.project_id
  address_type  = "INTERNAL"
  purpose       = "VPC_PEERING"
  prefix_length = 20
  network       = google_compute_network.dr.id

  lifecycle {
    prevent_destroy = true
  }
}

resource "google_service_networking_connection" "dr_psa" {
  network                 = google_compute_network.dr.id
  service                 = "servicenetworking.googleapis.com"
  reserved_peering_ranges = [google_compute_global_address.dr_psa.name]

  lifecycle {
    prevent_destroy = true
  }
}
