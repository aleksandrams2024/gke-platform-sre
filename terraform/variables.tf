variable "project_id" {
  description = "GCP project ID"
  type        = string
}

variable "region" {
  description = "GCP region"
  type        = string
  default     = "europe-west1"
}

variable "zone" {
  description = "Zone for the zonal GKE cluster (zonal = no cluster management fee for the first cluster)"
  type        = string
  default     = "europe-west1-b"
}

variable "cluster_name" {
  description = "GKE cluster name (also used as prefix for other resources)"
  type        = string
  default     = "sre-platform"
}

variable "github_repo" {
  description = "GitHub repository allowed to use Workload Identity Federation, as owner/name"
  type        = string
}

variable "wif_pool_id" {
  description = "Workload Identity Pool created by scripts/bootstrap.sh"
  type        = string
  default     = "github-pool"
}

variable "app_namespaces" {
  description = "Kubernetes namespaces whose KSA may impersonate the app GCP service account"
  type        = list(string)
  default     = ["demo-dev", "demo-prod"]
}

variable "ksa_name" {
  description = "Kubernetes service account name used by the app"
  type        = string
  default     = "demo-app"
}

variable "authorized_cidrs" {
  description = "CIDRs allowed to reach the GKE control plane. LAB DEFAULT IS OPEN (API is still IAM-authenticated). Restrict it, see README 'Known trade-offs'."
  type = list(object({
    name = string
    cidr = string
  }))
  default = [{ name = "lab-open", cidr = "0.0.0.0/0" }]
}

variable "node_machine_type" {
  type    = string
  default = "e2-standard-2"
}

variable "node_count" {
  type    = number
  default = 2
}

variable "use_spot" {
  description = "Use Spot VMs for nodes (cheap, can be preempted)"
  type        = bool
  default     = true
}
