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
  default = "nl-ams-2"
}

variable "k8s_version" {
  type        = string
  description = "Kapsule minor version: automatic patch upgrades need a minor-only version (production pins 1.36.6 while its upgrades are off)."
  default     = "1.36"
}

variable "node_type" {
  type = string
  # PRO2-XXS (2 vCPU, 8 GB RAM, amd64, ~EUR 40.95/mo in nl-ams-2) keeps the ops cluster
  # on production-grade hardware (~EUR 62/mo baseline with 1 node), isolates it in a separate
  # AZ from prod (nl-ams-1), and avoids competing with prod's PRO2-XS quota.
  description = "Kapsule node type for the operations cluster."
  default     = "PRO2-XXS"
}

variable "pool_size" {
  type        = number
  description = "Baseline node count. One 2 vCPU / 8 GB production-grade node fits hub Argo CD and central Grafana/Prometheus/Alertmanager; autoscales up to pool_max_size on spikes."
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
