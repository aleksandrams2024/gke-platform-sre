output "get_credentials" {
  value = "gcloud container clusters get-credentials ${google_container_cluster.primary.name} --zone ${var.zone} --project ${var.project_id}"
}

output "image_repository" {
  value = "${var.region}-docker.pkg.dev/${var.project_id}/${google_artifact_registry_repository.apps.repository_id}/demo-app"
}

output "app_sa_email" {
  value = google_service_account.app.email
}

output "deploy_sa_email" {
  value = google_service_account.deploy.email
}

output "kms_key" {
  value = google_kms_crypto_key.gke_secrets.id
}
