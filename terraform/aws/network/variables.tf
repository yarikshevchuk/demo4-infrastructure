variable "prefix" {
  type        = string
  default     = "demo4"
  description = "Default prefix for reosurce name tags"
}

variable "vpc_cidr" {
  type        = string
  default = "10.10.0.0/16"
  description = "AWS VPC cidr range"
}

variable "region" {
  type        = string
  default     = "eu-central-1"
  description = "Default AWS region"
}
variable "availability_zones" {
  type        = list(string)
  default     = ["eu-central-1a", "eu-central-1b"]
  description = "AWS availability zones. eu-central-1a and eu-central-1b used by default"
}

variable "multi_zone_nat" {
  type        = bool
  default     = false
  description = "Create one NAT Gateway per AZ. By default a single NAT Gateway in the first AZ is shared."
}

variable "aws_asn" {
  type        = number
  default     = 64512
  description = "Unique ASN used by BGP"
}
