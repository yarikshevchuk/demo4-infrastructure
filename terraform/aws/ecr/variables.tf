variable "prefix" {
  type        = string
  default     = "demo4"
  description = "Prefix for resource names (CONTRACTS.md section 3)"
}

variable "region" {
  type        = string
  default     = "eu-central-1"
  description = "AWS region"
}

variable "app_name" {
  type        = string
  default     = "cinema-booking"
  description = "Application name; repository name is <prefix>-<app_name>"
}

variable "keep_last_images" {
  type        = number
  default     = 20
  description = "How many most recent images to keep in the repository"
}

variable "untagged_expire_days" {
  type        = number
  default     = 7
  description = "Delete untagged images after this many days"
}
