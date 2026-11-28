# ---------- GKE nodes: minimal roles ----------
resource "google_service_account" "nodes" {
  account_id   = "${var.cluster_name}-nodes"
  display_name = "GKE nodes (least privilege)"
}

resource "google_project_iam_member" "nodes" {
  for_each = toset([
    "roles/container.defaultNodeServiceAccount", # Google's minimal role for node SAs (logging, monitoring, metadata)
    "roles/artifactregistry.reader",
  ])
  project = var.project_id
  role    = each.value
  member  = "serviceAccount:${google_service_account.nodes.email}"
}

# ---------- App identity (Workload Identity): pod -> GCP SA, no JSON keys ----------
resource "google_service_account" "app" {
  account_id   = "app-sa"
  display_name = "demo-app runtime identity"
}

resource "google_service_account_iam_member" "app_workload_identity" {
  for_each           = toset(var.app_namespaces)
  service_account_id = google_service_account.app.name
  role               = "roles/iam.workloadIdentityUser"
  member             = "serviceAccount:${var.project_id}.svc.id.goog[${each.value}/${var.ksa_name}]"

  depends_on = [google_container_cluster.primary]
}

# ---------- CI deploy identity (GitHub OIDC -> this SA, no keys) ----------
resource "google_service_account" "deploy" {
  account_id   = "gh-deploy"
  display_name = "GitHub Actions app deploy"
}

resource "google_project_iam_member" "deploy_gke" {
  project = var.project_id
  role    = "roles/container.developer"
  member  = "serviceAccount:${google_service_account.deploy.email}"
}

resource "google_artifact_registry_repository_iam_member" "deploy_push" {
  location   = google_artifact_registry_repository.apps.location
  repository = google_artifact_registry_repository.apps.name
  role       = "roles/artifactregistry.writer"
  member     = "serviceAccount:${google_service_account.deploy.email}"
}

resource "google_service_account_iam_member" "deploy_wif" {
  service_account_id = google_service_account.deploy.name
  role               = "roles/iam.workloadIdentityUser"
  member             = "principalSet://iam.googleapis.com/projects/${data.google_project.this.number}/locations/global/workloadIdentityPools/${var.wif_pool_id}/attribute.repository/${var.github_repo}"
}
