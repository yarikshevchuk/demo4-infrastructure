# ---------------------------------------------------------------
# Keyless GitLab CI -> GCP (Workload Identity Federation)
# GitLab job gets a short-lived OIDC token -> exchanges it for
# short-lived GCP credentials of the gitlab-deployer service account.
# No JSON keys anywhere. Owner: Yuliana.
# ---------------------------------------------------------------

data "google_project" "this" {}

resource "google_project_service" "apis" {
  for_each = toset([
    "iam.googleapis.com",
    "iamcredentials.googleapis.com",
    "sts.googleapis.com",
  ])
  service            = each.value
  disable_on_destroy = false
}

resource "google_iam_workload_identity_pool" "gitlab" {
  workload_identity_pool_id = "gitlab-pool"
  display_name              = "GitLab CI"
  description               = "Short-lived credentials for GitLab CI pipelines"
  depends_on                = [google_project_service.apis]
}

resource "google_iam_workload_identity_pool_provider" "gitlab" {
  workload_identity_pool_id          = google_iam_workload_identity_pool.gitlab.workload_identity_pool_id
  workload_identity_pool_provider_id = "gitlab"
  display_name                       = "GitLab OIDC"

  oidc {
    issuer_uri = var.gitlab_url
    # allowed_audiences left empty -> GCP accepts the provider's own resource name as "aud"
  }

  attribute_mapping = {
    "google.subject"           = "assertion.sub"
    "attribute.project_path"   = "assertion.project_path"
    "attribute.ref"            = "assertion.ref"
    "attribute.ref_protected"  = "assertion.ref_protected"
    "attribute.pipeline_source" = "assertion.pipeline_source"
  }

  # Tokens from any other GitLab project (or unprotected branch) are rejected outright
  attribute_condition = var.protected_refs_only ? "assertion.project_path == '${var.gitlab_project_path}' && assertion.ref_protected == 'true'" : "assertion.project_path == '${var.gitlab_project_path}'"
}

# Service account the pipeline acts as
resource "google_service_account" "deployer" {
  account_id   = "gitlab-deployer"
  display_name = "GitLab CI deployer (demo 4)"
}

# Deploy into GKE (get credentials via DNS endpoint + helm into the cluster)
resource "google_project_iam_member" "deployer_gke" {
  project = var.project_id
  role    = "roles/container.developer"
  member  = "serviceAccount:${google_service_account.deployer.email}"
}

# Only pipelines of that one GitLab project may impersonate the deployer SA
resource "google_service_account_iam_member" "wif_binding" {
  service_account_id = google_service_account.deployer.name
  role               = "roles/iam.workloadIdentityUser"
  member             = "principalSet://iam.googleapis.com/${google_iam_workload_identity_pool.gitlab.name}/attribute.project_path/${var.gitlab_project_path}"
}
