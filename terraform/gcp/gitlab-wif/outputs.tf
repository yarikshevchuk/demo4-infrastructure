output "wif_provider" {
  description = "Put into GitLab CI variable WIF_PROVIDER"
  value       = google_iam_workload_identity_pool_provider.gitlab.name
}

output "wif_audience" {
  description = "Value for id_tokens.aud in .gitlab-ci.yml"
  value       = "https://iam.googleapis.com/${google_iam_workload_identity_pool_provider.gitlab.name}"
}

output "deployer_service_account" {
  description = "Put into GitLab CI variable GCP_SERVICE_ACCOUNT"
  value       = google_service_account.deployer.email
}
