# Network roots

data "terraform_remote_state" "aws_network" {
  backend = "s3"
  config = {
    bucket = var.aws_network_state_bucket
    key    = var.aws_network_state_key
    region = var.aws_region
  }
}

data "terraform_remote_state" "gcp_network" {
  backend = "gcs"
  config = {
    bucket = var.gcp_network_state_bucket
    prefix = var.gcp_network_state_prefix
  }
}

data "google_compute_router" "vpn" {
  name    = data.terraform_remote_state.gcp_network.outputs.vpn_router_name
  network = data.terraform_remote_state.gcp_network.outputs.network_name
  region  = var.gcp_region
}

locals {
  tunnel_count = var.vpn_connection_count * 2

  gcp_asn         = data.google_compute_router.vpn.bgp[0].asn
  gcp_vpn_gw_id   = data.terraform_remote_state.gcp_network.outputs.ha_vpn_gateway_id
  gcp_vpn_gw_ips  = data.terraform_remote_state.gcp_network.outputs.ha_vpn_gateway_ips
  gcp_router_name = data.terraform_remote_state.gcp_network.outputs.vpn_router_name
  aws_vpn_gw_id   = data.terraform_remote_state.aws_network.outputs.vpn_gateway_id

  # One entry per tunnel: index i -> AWS connection floor(i/2), tunnel 1 or 2 of that connection
  tunnels = [
    for i in range(local.tunnel_count) : {
      connection    = floor(i / 2)
      gcp_interface = floor(i / 2)
      outside_ip    = i % 2 == 0 ? aws_vpn_connection.this[floor(i / 2)].tunnel1_address : aws_vpn_connection.this[floor(i / 2)].tunnel2_address
      gcp_bgp_ip    = i % 2 == 0 ? aws_vpn_connection.this[floor(i / 2)].tunnel1_cgw_inside_address : aws_vpn_connection.this[floor(i / 2)].tunnel2_cgw_inside_address
      aws_bgp_ip    = i % 2 == 0 ? aws_vpn_connection.this[floor(i / 2)].tunnel1_vgw_inside_address : aws_vpn_connection.this[floor(i / 2)].tunnel2_vgw_inside_address
      aws_asn       = i % 2 == 0 ? aws_vpn_connection.this[floor(i / 2)].tunnel1_bgp_asn : aws_vpn_connection.this[floor(i / 2)].tunnel2_bgp_asn
    }
  ]
}

# Pre-shared keys (letters only: AWS forbids keys starting with 0 and most special characters)

resource "random_password" "psk" {
  count = local.tunnel_count

  length  = 32
  special = false
  numeric = false
}

# AWS side

resource "aws_customer_gateway" "gcp" {
  count = var.vpn_connection_count

  bgp_asn    = local.gcp_asn
  ip_address = local.gcp_vpn_gw_ips[count.index]
  type       = "ipsec.1"

  tags = {
    Name = "${var.prefix}-cgw-gcp-${count.index}"
  }
}

resource "aws_vpn_connection" "this" {
  count = var.vpn_connection_count

  vpn_gateway_id      = local.aws_vpn_gw_id
  customer_gateway_id = aws_customer_gateway.gcp[count.index].id
  type                = "ipsec.1"
  static_routes_only  = false

  tunnel1_inside_cidr   = var.tunnel_inside_cidrs[count.index * 2]
  tunnel2_inside_cidr   = var.tunnel_inside_cidrs[count.index * 2 + 1]
  tunnel1_preshared_key = random_password.psk[count.index * 2].result
  tunnel2_preshared_key = random_password.psk[count.index * 2 + 1].result
  tunnel1_ike_versions  = ["ikev2"]
  tunnel2_ike_versions  = ["ikev2"]

  tags = {
    Name = "${var.prefix}-vpn-gcp-${count.index}"
  }
}

# GCP side

resource "google_compute_external_vpn_gateway" "aws" {
  name            = "${var.prefix}-aws-vpn-gw"
  redundancy_type = var.vpn_connection_count == 2 ? "FOUR_IPS_REDUNDANCY" : "TWO_IPS_REDUNDANCY"

  dynamic "interface" {
    for_each = local.tunnels
    content {
      id         = interface.key
      ip_address = interface.value.outside_ip
    }
  }
}

resource "google_compute_vpn_tunnel" "aws" {
  count = local.tunnel_count

  name                            = "${var.prefix}-vpn-tunnel-${count.index}"
  region                          = var.gcp_region
  vpn_gateway                     = local.gcp_vpn_gw_id
  vpn_gateway_interface           = local.tunnels[count.index].gcp_interface
  peer_external_gateway           = google_compute_external_vpn_gateway.aws.id
  peer_external_gateway_interface = count.index
  shared_secret                   = random_password.psk[count.index].result
  router                          = local.gcp_router_name
  ike_version                     = 2
}

resource "google_compute_router_interface" "aws" {
  count = local.tunnel_count

  name       = "${var.prefix}-vpn-if-${count.index}"
  router     = local.gcp_router_name
  region     = var.gcp_region
  ip_range   = "${local.tunnels[count.index].gcp_bgp_ip}/30"
  vpn_tunnel = google_compute_vpn_tunnel.aws[count.index].name
}

resource "google_compute_router_peer" "aws" {
  count = local.tunnel_count

  name                      = "${var.prefix}-vpn-peer-${count.index}"
  router                    = local.gcp_router_name
  region                    = var.gcp_region
  interface                 = google_compute_router_interface.aws[count.index].name
  peer_ip_address           = local.tunnels[count.index].aws_bgp_ip
  peer_asn                  = tonumber(local.tunnels[count.index].aws_asn)
  advertised_route_priority = 100
}
