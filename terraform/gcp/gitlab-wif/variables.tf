variable "project_id" {
  type    = string
  default = "uats-005-infra"
}

variable "gitlab_url" {
  description = "GitLab external_url, MUST be https:// and match the 'iss' claim of GitLab tokens exactly (no trailing slash)"
  type        = string

  validation {
    condition     = startswith(var.gitlab_url, "https://") && !endswith(var.gitlab_url, "/")
    error_message = "gitlab_url must start with https:// and must not end with /."
  }
}

variable "gitlab_project_path" {
  description = "Path of the app project in GitLab, e.g. uats-005/cinema-booking. Only this project may deploy."
  type        = string
}

variable "protected_refs_only" {
  description = "Allow only pipelines on protected branches/tags (e.g. main) to get GCP access"
  type        = bool
  default     = true
}
