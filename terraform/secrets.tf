# Only the secret container is managed here. The value is added out-of-band so it never lands in Terraform state:
#   printf 'my-value' | gcloud secrets versions add app-api-key --data-file=-
resource "google_secret_manager_secret" "app_api_key" {
  secret_id = "app-api-key"

  replication {
    auto {}
  }

  depends_on = [google_project_service.apis]
}

resource "google_secret_manager_secret_iam_member" "app_reads_secret" {
  secret_id = google_secret_manager_secret.app_api_key.id
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${google_service_account.app.email}"
}
