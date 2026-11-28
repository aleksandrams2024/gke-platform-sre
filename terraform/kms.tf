resource "google_kms_key_ring" "main" {
  name     = "${var.cluster_name}-kr-${random_id.suffix.hex}"
  location = var.region

  depends_on = [google_project_service.apis]
}

# Key used for GKE application-layer secrets encryption (etcd secrets)
resource "google_kms_crypto_key" "gke_secrets" {
  name            = "gke-secrets"
  key_ring        = google_kms_key_ring.main.id
  rotation_period = "7776000s" # 90 days
}

resource "google_project_service_identity" "gke" {
  provider = google-beta
  service  = "container.googleapis.com"

  depends_on = [google_project_service.apis]
}

resource "google_kms_crypto_key_iam_member" "gke_uses_key" {
  crypto_key_id = google_kms_crypto_key.gke_secrets.id
  role          = "roles/cloudkms.cryptoKeyEncrypterDecrypter"
  # Explicit GKE service agent email: the service identity resource above makes sure it exists,
  # but its "email" attribute is not guaranteed to be populated for every service.
  member = "serviceAccount:service-${data.google_project.this.number}@container-engine-robot.iam.gserviceaccount.com"

  depends_on = [google_project_service_identity.gke]
}

# IAM is eventually consistent: without this pause the first cluster creation can fail with
# "Cloud KMS key ... permission denied" because the grant above has not propagated yet.
resource "time_sleep" "wait_kms_iam" {
  create_duration = "60s"

  depends_on = [google_kms_crypto_key_iam_member.gke_uses_key]
}
