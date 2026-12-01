output "network_id" {
  value = google_compute_network.main.id
}

output "network_name" {
  value = google_compute_network.main.name
}

output "subnet_id" {
  value = google_compute_subnetwork.gke.id
}

output "subnet_cidr" {
  value = google_compute_subnetwork.gke.ip_cidr_range
}

output "subnet_name" {
  value = google_compute_subnetwork.gke.name
}

output "pods_range_name" {
  value = google_compute_subnetwork.gke.secondary_ip_range[0].range_name
}

output "pods_cidr" {
  value = google_compute_subnetwork.gke.secondary_ip_range[0].ip_cidr_range
}

output "services_range_name" {
  value = google_compute_subnetwork.gke.secondary_ip_range[1].range_name
}

output "services_cidr" {
  value = google_compute_subnetwork.gke.secondary_ip_range[1].ip_cidr_range
}

output "nat_name" {
  value = google_compute_router_nat.this.name
}

output "psa_range_name" {
  value = google_compute_global_address.psa.name
}

output "psa_cidr" {
  value = "${google_compute_global_address.psa.address}/${google_compute_global_address.psa.prefix_length}"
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