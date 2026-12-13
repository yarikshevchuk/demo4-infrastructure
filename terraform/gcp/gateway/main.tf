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

# ---------------------------------------------------------------
# Extra hostnames for team 1 (e.g. team1.136-68-49-91.sslip.io).
# sslip.io resolves any <name>.<ip>.sslip.io to the same IP, so no DNS setup.
# One certificate per hostname: a problem with one does not block the others.
# ---------------------------------------------------------------
resource "google_certificate_manager_certificate" "sub" {
  for_each = toset(var.subdomains)
  name     = "gw-cert-${each.key}"

  managed {
    domains = ["${each.key}.${local.domain}"]
  }

  depends_on = [google_project_service.certificatemanager]
}

resource "google_certificate_manager_certificate_map_entry" "sub" {
  for_each     = toset(var.subdomains)
  name         = "gw-entry-${each.key}"
  map          = google_certificate_manager_certificate_map.main.name
  hostname     = "${each.key}.${local.domain}"
  certificates = [google_certificate_manager_certificate.sub[each.key].id]
}
