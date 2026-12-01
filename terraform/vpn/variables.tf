variable "prefix" {
  type        = string
  default     = "demo4"
  description = "Default prefix for resource names"
}

variable "project_id" {
  type        = string
  description = "GCP project ID"
}

variable "aws_region" {
  type        = string
  default     = "eu-central-1"
  description = "Default AWS region"
}

variable "gcp_region" {
  type        = string
  default     = "europe-central2"
  description = "Default GCP region (Warsaw)"
}

variable "vpn_connection_count" {
  type        = number
  default     = 2
  description = "Number of AWS VPN connections. 2 = 4 tunnels (HA, 99.99% SLA). 1 = 2 tunnels (half the cost, no SLA)"

  validation {
    condition     = contains([1, 2], var.vpn_connection_count)
    error_message = "vpn_connection_count must be 1 or 2."
  }
}

variable "tunnel_inside_cidrs" {
  type        = list(string)
  default     = ["169.254.10.0/30", "169.254.10.4/30", "169.254.11.0/30", "169.254.11.4/30"]
  description = "BGP inside ranges, one /30 per tunnel (order: connection 0 tunnel 1, connection 0 tunnel 2, connection 1 tunnel 1, connection 1 tunnel 2)"

  validation {
    condition     = length(var.tunnel_inside_cidrs) == 4
    error_message = "Exactly 4 inside ranges are required (unused ones are ignored when vpn_connection_count = 1)."
  }
}

# Remote state of the network roots

variable "aws_network_state_bucket" {
  type        = string
  default     = "demo4-cinemabooking-tfstate-eu-central-1"
  description = "S3 bucket with the aws/network state"
}

variable "aws_network_state_key" {
  type        = string
  default     = "aws/network/terraform.tfstate"
  description = "Key of the aws/network state"
}

variable "gcp_network_state_bucket" {
  type        = string
  default     = "demo4-cinemabooking-tfstate-gcp"
  description = "GCS bucket with the gcp/network state"
}

variable "gcp_network_state_prefix" {
  type        = string
  default     = "demo4/gcp/network"
  description = "Prefix of the gcp/network state"
}
