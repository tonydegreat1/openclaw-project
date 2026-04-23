variable "project_id" {
  type        = string
  description = "GCP project ID hosting the cluster."
}

variable "region" {
  type        = string
  default     = "us-central1"
  description = "GCP region for the cluster and regional resources."
}

variable "cluster_name" {
  type        = string
  default     = "openclaw-gke"
  description = "Name of the GKE cluster."
}

variable "node_machine_type" {
  type        = string
  default     = "e2-medium"
  description = "Machine type for GKE nodes."
}

variable "node_min_count" {
  type        = number
  default     = 1
  description = "Minimum nodes per zone in the primary pool."
}

variable "node_max_count" {
  type        = number
  default     = 3
  description = "Maximum nodes per zone in the primary pool."
}

variable "app_sa_name" {
  type        = string
  default     = "openclaw"
  description = "Name of the GCP service account the app runs as via Workload Identity."
}

variable "k8s_namespace" {
  type        = string
  default     = "openclaw"
  description = "Kubernetes namespace the app is deployed in (used for WI binding)."
}

variable "k8s_service_account" {
  type        = string
  default     = "openclaw-sa"
  description = "Kubernetes service account the app pods use."
}

variable "github_repository" {
  type        = string
  default     = ""
  description = "GitHub repo in 'owner/repo' form. Empty disables Workload Identity Federation for CI."
}
