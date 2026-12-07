variable "project_id" {
  type    = string
  default = "c581992c-8cce-4c75-acef-2b2a1cc0aea9"
}

variable "region" {
  type    = string
  default = "nl-ams"
}

variable "zone" {
  type    = string
  default = "nl-ams-1"
}

variable "tag" {
  type    = string
  default = "dembrane-prod"
}

variable "k8s_version" {
  type    = string
  default = "1.36"
}

variable "node_type" {
  type = string
  # DigitalOcean production runs s-4vcpu-8gb (4 vCPU, 8 GB), autoscaling 2 to 6. PRO2-XS is
  # amd64 (the images are amd64 only) with the same 4 vCPU and twice the memory.
  description = "Kapsule node type."
  default     = "PRO2-XS"
}

variable "pool_size" {
  type    = number
  default = 2
}

variable "pool_max_size" {
  type    = number
  default = 6
}

variable "db_node_type" {
  type = string
  # DigitalOcean production runs db-s-2vcpu-4gb, one node. db-pro2-xxs has the same 2 vCPU and
  # twice the memory; with the standby it is the smallest HA-capable step up.
  description = "RDB node type."
  default     = "db-pro2-xxs"
}

variable "db_volume_gb" {
  type        = number
  description = "Database volume. Size it from the DigitalOcean database's used space plus a year of growth before the first apply; it can grow later but not shrink."
  default     = 50
}

variable "cors_origins" {
  type = list(string)
  default = [
    "https://dashboard.dembrane.com",
    "https://portal.dembrane.com",
  ]
}

variable "secrets_dir" {
  type        = string
  description = "Where credentials are written, mode 600. Never inside a repo."
  default     = "~/.config/dembrane-prod"
}

variable "kubeconfig_path" {
  type    = string
  default = "~/.kube/prod.yaml"
}

# ---- DNS: off until the switch night -----------------------------------------

variable "dns_enabled" {
  type        = bool
  description = "Creates the Cloudflare records that point production's hostnames at Scaleway. Flips only on the switch night; until then dashboard, portal, api and grafana stay on DigitalOcean."
  default     = false
}

variable "dns_switch_confirmation" {
  type        = string
  description = "Must be exactly 'point-production-at-scaleway' for dns_enabled to take effect."
  default     = ""
}

variable "base_domain" {
  type        = string
  description = "Domain the records are made under (dembrane.com on the switch night). No default on purpose."
  default     = null
}

variable "hosts" {
  type    = list(string)
  default = ["dashboard", "portal", "api", "grafana"]
}

variable "existing_record_ids" {
  type        = map(string)
  description = "Cloudflare ids of the A records that exist today for the hosts (key a-<host>), imported by the switch apply so each name keeps one record and the apply moves it, not adds beside it."
  default     = {}
}

variable "cloudflare_dns_token" {
  type      = string
  sensitive = true
  default   = null
}

variable "cloudflare_zone_id" {
  type    = string
  default = null
}

variable "app_key_generation" {
  type        = number
  description = "Bump to replace the app's API key."
  default     = 1
}
