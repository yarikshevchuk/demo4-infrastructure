variable "project_id" {
  type    = string
  default = "uats-005-infra"
}

variable "subdomains" {
  description = "Extra hostnames <name>.<ip-with-dashes>.sslip.io on the same Gateway, each with its own Google-managed certificate"
  type        = list(string)
  default     = ["team1", "team1-staging"]
}
