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

variable "gitlab_project_path" {
  type        = string
  default     = "demo4/cinema-booking"
  description = "GitLab project allowed to push images. Renaming or moving the project, or customising its OIDC sub claim, breaks auth."
}

variable "allowed_branches" {
  type        = list(string)
  default     = ["main"]
  description = "Branches allowed to assume the role. Keep them protected in GitLab: AWS cannot check the ref_protected claim."

  validation {
    condition     = length(var.allowed_branches) > 0
    error_message = "allowed_branches must list at least one branch."
  }
}

variable "audience" {
  type        = string
  default     = "sts.amazonaws.com"
  description = "aud claim; must equal id_tokens.<NAME>.aud in .gitlab-ci.yml"
}

variable "ecr_repository_name" {
  type        = string
  default     = "demo4-cinema-booking"
  description = "ECR repository the role may push to and pull from (terraform/aws/ecr)"
}
