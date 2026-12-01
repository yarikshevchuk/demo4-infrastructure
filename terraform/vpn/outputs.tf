output "aws_vpn_connection_ids" {
  value = aws_vpn_connection.this[*].id
}

output "aws_tunnel_outside_ips" {
  value = local.tunnels[*].outside_ip
}

output "gcp_vpn_tunnel_names" {
  value = google_compute_vpn_tunnel.aws[*].name
}

output "bgp_sessions" {
  description = "GCP BGP IP <-> AWS BGP IP per tunnel"
  value = [
    for t in local.tunnels : "${t.gcp_bgp_ip} <-> ${t.aws_bgp_ip}"
  ]
}
