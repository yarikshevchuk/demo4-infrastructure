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

variable "gitlab_token" {
  type        = string
  sensitive   = true
  description = "GitLab admin personal access token (scope create_runner). Pass as TF_VAR_gitlab_token, never in tfvars."
}

variable "ecr_repository_arns" {
  type = list(string)
  # D1 placeholder until the ECR repository names are in CONTRACTS.md.
  default     = ["arn:aws:ecr:eu-central-1:513002790318:repository/demo4-*"]
  description = "ECR repositories the runner jobs may push to / pull from"
}

variable "manager_instance_type" {
  type        = string
  default     = "t3.micro"
  description = "Runner Manager instance type"
}

variable "runner_instance_types" {
  type        = list(string)
  default     = ["t3.medium", "t3a.medium", "t2.medium"]
  description = "Spot instance types for the runner ASG (mixed instances overrides)"

  validation {
    condition     = length(var.runner_instance_types) > 0
    error_message = "runner_instance_types must list at least one instance type."
  }
}

variable "runner_root_volume_size" {
  type        = number
  default     = 30
  description = "Runner root volume size, GB"
}

variable "runner_max_instances" {
  type        = number
  default     = 3
  description = "Max runner instances in the ASG"
}
