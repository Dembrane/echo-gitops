variable "project_id" {
  type        = string
  description = "The Scaleway project dembrane-staging. No default, so a plan cannot land in the wrong project by omission."
}

variable "region" {
  type    = string
  default = "nl-ams"
}

variable "zone" {
  type        = string
  description = "Production's zone, so staging meets the same zone limits and network first."
  default     = "nl-ams-1"
}

variable "k8s_version" {
  type        = string
  description = "Minor version with automatic patch upgrades: staging takes each patch before production does."
  default     = "1.36"
}

variable "node_type" {
  type = string
  # DEV1-L (4 shared vCPU, 8 GB, amd64, about EUR 31 a month) fits the whole app at one replica
  # each plus the add-ons on one node, for less than a PRO2-XXS with half the CPU.
  description = "Kapsule node type."
  default     = "DEV1-L"
}

variable "pool_size" {
  type    = number
  default = 1
}

variable "pool_max_size" {
  type    = number
  default = 2
}

variable "db_node_type" {
  type        = string
  description = "The smallest PostgreSQL node: staging holds a few GB and little traffic."
  default     = "db-dev-s"
}

variable "db_volume_gb" {
  type        = number
  description = "Database volume in GB. It can grow but not shrink."
  default     = 20
}

variable "cors_origins" {
  type = list(string)
  default = [
    "https://dashboard.staging.dembrane.com",
    "https://portal.staging.dembrane.com",
  ]
}

variable "secrets_dir" {
  type        = string
  description = "Where credentials are written, mode 600. Never inside a repo."
  default     = "~/.config/dembrane-staging"
}

variable "kubeconfig_path" {
  type    = string
  default = "~/.kube/scaleway-staging.yaml"
}

