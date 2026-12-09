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
  # DEV1-L (4 vCPU, 8 GB RAM, amd64, ~EUR 35/mo incl. IPv4 in nl-ams-1) keeps the ops
  # cluster lean (~EUR 56/mo baseline with 1 node) and avoids competing with production's
  # PRO2-XS quota (4 in nl-ams-1). Matches infra/scaleway/variables.tf.
  description = "Kapsule node type for the operations cluster."
  default     = "DEV1-L"
}

variable "pool_size" {
  type        = number
  description = "Baseline node count. One 4 vCPU / 8 GB node fits hub Argo CD and central Grafana/Prometheus/Alertmanager; autoscales up to pool_max_size on spikes."
  default     = 1
}

variable "pool_max_size" {
  type        = number
  description = "Upper bound for cluster autoscaling during heavy reconciliation or query spikes."
  default     = 2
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
