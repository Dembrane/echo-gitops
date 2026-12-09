variable "organization_id" {
  type    = string
  default = "c581992c-8cce-4c75-acef-2b2a1cc0aea9"
}

variable "legacy_project_id" {
  type        = string
  description = "The first project (eu-dembrane-web-prod): the EU instance, the production uploads bucket and the dembrane.com email domain."
  default     = "c581992c-8cce-4c75-acef-2b2a1cc0aea9"
}

variable "operator_rights_enabled" {
  type        = bool
  description = "Gives the dembrane-prod-operator application its rights. Off until the account owner says yes: until then the application and its key can do nothing."
  default     = false
}

variable "ops_operator_rights_enabled" {
  type        = bool
  description = "Gives the dembrane-ops-operator application AllProductsFullAccess on dembrane-ops. Off until the account owner says yes."
  default     = false
}

variable "secrets_dir" {
  type        = string
  description = "Where the operator key is written, mode 600. Never inside a repo."
  default     = "~/.config/dembrane-org"
}
