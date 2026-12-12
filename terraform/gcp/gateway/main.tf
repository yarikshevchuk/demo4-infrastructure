# ---------------------------------------------------------------
# HTTPS for main-gateway (owner: Yuliana)
# static IP + free hostname <ip-with-dashes>.sslip.io + Google-managed certificate
# ---------------------------------------------------------------

resource "google_project_service" "certificatemanager" {
  service            = "certificatemanager.googleapis.com"
  disable_on_destroy = false
}

# New static IP owned by Terraform (the old one is GKE-managed and can't be re-reserved)
resource "google_compute_global_address" "gateway" {
  name = "gateway-ip"
}

locals {
  # 8.232.123.201 -> 8-232-123-201.sslip.io (public DNS that always resolves to that IP)
  domain = "${replace(google_compute_global_address.gateway.address, ".", "-")}.sslip.io"
}

# Google-managed certificate, validated through the load balancer itself
resource "google_certificate_manager_certificate" "main" {
  name = "main-gateway-cert"

  managed {
    domains = [local.domain]
  }

  depends_on = [google_project_service.certificatemanager]
}

resource "google_certificate_manager_certificate_map" "main" {
  name       = "main-gateway-certmap"
  depends_on = [google_project_service.certificatemanager]
}

resource "google_certificate_manager_certificate_map_entry" "main" {
  name         = "main-gateway-entry"
  map          = google_certificate_manager_certificate_map.main.name
  hostname     = local.domain
  certificates = [google_certificate_manager_certificate.main.id]
}
