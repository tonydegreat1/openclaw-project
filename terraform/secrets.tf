# Secret Manager — secrets live here, never in git or Helm values.
# The app pod reads the latest version at startup via its service account.
resource "google_secret_manager_secret" "app_api_key" {
  secret_id = "openclaw-api-key"

  replication {
    auto {}
  }

  depends_on = [google_project_service.services]
}

resource "google_secret_manager_secret_iam_member" "app_accessor" {
  secret_id = google_secret_manager_secret.app_api_key.id
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${google_service_account.app.email}"
}
