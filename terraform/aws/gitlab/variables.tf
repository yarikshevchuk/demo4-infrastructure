variable "prefix" {
  type        = string
  default     = "demo4"
  description = "Default prefix for resource name tags"
}

variable "region" {
  type        = string
  default     = "eu-central-1"
  description = "Default AWS region"
}

variable "instance_type" {
  type        = string
  default     = "t3.large"
  description = "GitLab server instance type (GitLab CE needs >= 4 GB RAM)"
}

variable "root_volume_size" {
  type        = number
  default     = 50
  description = "GitLab server root volume size, GB"
}

variable "my_ip" {
  type        = string
  description = "Admin public IPv4 address (no mask), the only source allowed to SSH to the GitLab server"

  validation {
    condition = (
      can(regex("^\\d{1,3}(\\.\\d{1,3}){3}$", var.my_ip)) &&
      can(cidrhost("${var.my_ip}/32", 0)) &&
      var.my_ip != "0.0.0.0"
    )
    error_message = "my_ip must be a single IPv4 address, e.g. 203.0.113.10 (no /mask)."
  }
}

variable "ssh_public_key_path" {
  type        = string
  description = "Path to the SSH public key for the GitLab server key pair"
}

variable "enable_https" {
  type        = bool
  default     = true
  description = "Serve GitLab over HTTPS on <eip>.sslip.io with a Let's Encrypt certificate"
}
