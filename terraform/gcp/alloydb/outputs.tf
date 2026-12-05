output "alloydb_cluster_name" {
  value = google_alloydb_cluster.main.name
}

output "alloydb_instance_name" {
  value = google_alloydb_instance.primary.name
}

output "alloydb_private_ip" {
  value = google_alloydb_instance.primary.ip_address
}

output "db_name" {
  value = var.db_name
}

output "db_user" {
  value = var.db_user
}

output "secret_ids" {
  value = { for k, v in google_secret_manager_secret.db : k => v.secret_id }
}

output "backup_bucket_name" {
  value = google_storage_bucket.alloydb_backups.name
}