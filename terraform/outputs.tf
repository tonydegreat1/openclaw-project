output "kubernetes_cluster_name" {
  value       = google_container_cluster.gke.name
  description = "GKE Cluster name"
}

output "kubernetes_cluster_host" {
  value       = google_container_cluster.gke.endpoint
  sensitive   = true
  description = "GKE Cluster host"
}

output "region" {
  value       = var.region
  description = "GCP region"
}

output "project_id" {
  value       = var.project_id
  description = "GCP Project ID"
}

output "artifact_registry_repository" {
  value       = google_artifact_registry_repository.repo.repository_id
  description = "Artifact Registry repository ID"
}

output "artifact_registry_host" {
  value       = "${var.region}-docker.pkg.dev"
  description = "Artifact Registry hostname for docker login"
}

output "image_repository" {
  value       = "${var.region}-docker.pkg.dev/${var.project_id}/${google_artifact_registry_repository.repo.repository_id}/openclaw"
  description = "Fully-qualified image repository for the app"
}

output "app_service_account_email" {
  value       = google_service_account.app.email
  description = "GCP service account email used by the app (via Workload Identity)"
}

output "ci_service_account_email" {
  value       = google_service_account.ci.email
  description = "GCP service account email used by GitHub Actions"
}

output "workload_identity_provider" {
  value       = try(google_iam_workload_identity_pool_provider.github[0].name, "")
  description = "Full resource name of the WIF provider for GitHub Actions. Empty if github_repository not set."
}

output "app_secret_name" {
  value       = google_secret_manager_secret.app_api_key.secret_id
  description = "Secret Manager secret ID the app reads at startup."
}

output "gke_get_credentials_command" {
  value       = "gcloud container clusters get-credentials ${google_container_cluster.gke.name} --region ${var.region} --project ${var.project_id}"
  description = "Convenience command to configure kubectl."
}
