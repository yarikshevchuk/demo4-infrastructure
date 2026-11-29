output "network_id" {
  value = google_compute_network.main.id
}

output "network_name" {
  value = google_compute_network.main.name
}

output "subnet_id" {
  value = google_compute_subnetwork.gke.id
}

output "pods_range_name" {
  value = google_compute_subnetwork.gke.secondary_ip_range[0].range_name
}

output "services_range_name" {
  value = google_compute_subnetwork.gke.secondary_ip_range[1].range_name
}

output "psa_range_name" {
  value = google_compute_global_address.psa.name
}

output "ha_vpn_gateway_id" {
  value = google_compute_ha_vpn_gateway.main.id
}

output "ha_vpn_gateway_ips" {
  value = google_compute_ha_vpn_gateway.main.vpn_interfaces[*].ip_address
}

output "vpn_router_name" {
  value = google_compute_router.vpn.name
}
