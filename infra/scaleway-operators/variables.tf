variable "organization_id" {
  type    = string
  default = "c581992c-8cce-4c75-acef-2b2a1cc0aea9"
}

variable "legacy_project_id" {
  type        = string
  description = "The first project (eu-dembrane-web-prod), where this root's state bucket lives."
  default     = "c581992c-8cce-4c75-acef-2b2a1cc0aea9"
}

variable "staging_project_id" {
  type        = string
  description = "dembrane-staging, made by infra/scaleway-org."
  default     = "c06d5cc2-d2b9-4d87-a646-3964191d769d"
}

variable "secrets_dir_ops" {
  type        = string
  description = "Where the ops keys are written, mode 600. Never inside a repo."
  default     = "~/.config/dembrane-ops"
}

variable "secrets_dir_staging" {
  type        = string
  description = "Where the staging keys are written, mode 600. Never inside a repo."
  default     = "~/.config/dembrane-staging"
}
