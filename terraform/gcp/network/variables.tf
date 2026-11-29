variable "prefix" {
  type        = string
  default     = "demo4"
  description = "Default prefix for resource names"
}

variable "project_id" {
  type        = string
  description = "GCP project ID"
}

variable "region" {
  type        = string
  default     = "europe-west3"
  description = "Default GCP region (Frankfurt, closest to eu-central-1)"
}

variable "subnet_cidr" {
  type        = string
  default     = "10.20.0.0/20"
  description = "Primary range of the GKE subnet (nodes)"
}

variable "pods_cidr" {
  type        = string
  default     = "10.24.0.0/14"
  description = "Secondary range for GKE pods"
}

variable "services_cidr" {
  type        = string
  default     = "10.28.0.0/20"
  description = "Secondary range for GKE services"
}

variable "psa_cidr" {
  type        = string
  default     = "10.30.0.0/20"
  description = "Private Service Access range (AlloyDB)"
}

variable "gke_master_cidr" {
  type        = string
  default     = "172.16.0.0/28"
  description = "GKE control plane range. Advertised to AWS over BGP so runners can reach the GKE API"
}

variable "gcp_asn" {
  type        = number
  default     = 64513
  description = "Unique ASN used by BGP on the Cloud Router"
}
