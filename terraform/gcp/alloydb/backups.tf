data "google_project" "current" {
  project_id = var.project_id
}

resource "google_storage_bucket" "alloydb_backups" {
  name                        = "${var.project_id}-${var.prefix}-alloydb-backups"
  location                    = var.region
  force_destroy               = true
  public_access_prevention    = "enforced"
  uniform_bucket_level_access = true

  lifecycle_rule {
    action {
      type = "Delete"
    }
    condition {
      age = 30
    }
  }
}

resource "google_storage_bucket_iam_member" "backup_bucket_creator" {
  bucket = google_storage_bucket.alloydb_backups.name
  role   = "roles/storage.objectCreator"
  member = "principal://iam.googleapis.com/projects/${data.google_project.current.number}/locations/global/workloadIdentityPools/${var.project_id}.svc.id.goog/subject/ns/${var.gke_namespace}/sa/alloydb-backup-sa"
}