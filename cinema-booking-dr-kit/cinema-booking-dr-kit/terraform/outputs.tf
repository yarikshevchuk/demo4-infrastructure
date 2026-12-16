output "cluster_name" { value = google_container_cluster.dr.name }
output "cluster_location" { value = google_container_cluster.dr.location }
output "network_name" { value = google_compute_network.dr.name }
output "subnet_name" { value = google_compute_subnetwork.dr.name }
output "velero_service_account" {value = "velero@uats-005-infra.iam.gserviceaccount.com" }
