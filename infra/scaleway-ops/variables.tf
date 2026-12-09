variable "project_id" {
  type        = string
  description = "The Scaleway project dembrane-ops, created by infra/scaleway-org. No default, so a plan cannot land in the wrong project by omission."
}

variable "region" {
  type    = string
  default = "nl-ams"
}

variable "zone" {
  type    = string
  default = "nl-ams-1"
}

variable "k8s_version" {
  type        = string
  description = "Full Kapsule Kubernetes version (matches infra/scaleway-prod)."
  default     = "1.36.6"
}

variable "node_type" {
  type = string
  # PRO2-XXS (2 vCPU, 8 GB RAM, amd64, ~EUR 40.95/mo in nl-ams-1) keeps the ops cluster
  # well within EUR 100-180/mo with two nodes (4 vCPU, 16 GB total) and avoids colliding
  # with production's PRO2-XS quota (4 in nl-ams-1). PRO2-XS (4 vCPU, 16 GB, ~EUR 81.91/mo)
  # or DEV1-L (4 vCPU, 8 GB) can be substituted here if more headroom is needed.
  description = "Kapsule node type for the operations cluster."
  default     = "PRO2-XXS"
}

variable "pool_size" {
  type        = number
  description = "Baseline node count. Two nodes keep hub Argo CD and central Grafana/Alertmanager available through node maintenance and autohealing."
  default     = 2
}

variable "pool_max_size" {
  type        = number
  description = "Upper bound for cluster autoscaling during heavy reconciliation or query spikes."
  default     = 3
}

variable "auto_upgrade_enabled" {
  type        = bool
  description = "Automatic patch upgrades on the Kapsule control plane during the Sunday maintenance window."
  default     = true
}

variable "secrets_dir" {
  type        = string
  description = "Where local metadata (infra.env) is written, mode 600. Never inside a repo."
  default     = "~/.config/dembrane-ops"
}

variable "kubeconfig_path" {
  type        = string
  description = "Where the ops cluster kubeconfig is written, mode 600."
  default     = "~/.kube/scaleway-ops.yaml"
}
