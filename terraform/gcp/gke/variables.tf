variable "project_id" {
  type    = string
  default = "uats-005-infra"
}

variable "region" {
  type    = string
  default = "europe-central2"
}

variable "zone" {
  description = "Zonal cluster = cheaper (one free zonal cluster fee per billing account)"
  type        = string
  default     = "europe-central2-a"
}

variable "cluster_name" {
  type    = string
  default = "uats-005-gke"
}

# ---- From Yaroslav's network (agree on these names!) ----
variable "network_name" {
  type = string
}

variable "subnet_name" {
  type = string
}

variable "pods_range_name" {
  description = "Secondary range name in the subnet for Pod IPs"
  type        = string
  default     = "pods"
}

variable "services_range_name" {
  description = "Secondary range name in the subnet for Service IPs"
  type        = string
  default     = "services"
}

variable "master_cidr" {
  description = "/28 for the control plane of a private cluster; must not overlap other ranges"
  type        = string
  default     = "172.16.0.0/28"
}

variable "enable_private_endpoint" {
  description = "Turn OFF the public IP endpoint. Set true only after everyone switched to --dns-endpoint"
  type        = bool
  default     = false
}

variable "master_authorized_networks" {
  description = "Who may call the Kubernetes API (your IP, GitLab runners NAT IP, AWS VPC via VPN)"
  type = list(object({
    cidr = string
    name = string
  }))
  default = []
}

# ---- Nodes ----
variable "machine_type" {
  description = "e2-standard-4 (4 vCPU/16GB) — Elasticsearch needs the memory"
  type        = string
  default     = "e2-standard-4"
}

variable "min_nodes" {
  type    = number
  default = 2
}

variable "max_nodes" {
  type    = number
  default = 4
}

variable "disk_size_gb" {
  type    = number
  default = 50
}
