output "domain" {
  value = local.domain
}

output "url" {
  value = "https://${local.domain}"
}

output "static_ip_name" {
  value = google_compute_global_address.gateway.name
}

output "certmap_name" {
  value = google_certificate_manager_certificate_map.main.name
}

output "check_certificate_command" {
  value = "gcloud certificate-manager certificates describe main-gateway-cert --project ${var.project_id} --format=\"value(managed.state, managed.authorizationAttemptInfo)\""
}

output "subdomain_urls" {
  value = { for s in var.subdomains : s => "https://${s}.${local.domain}" }
}
