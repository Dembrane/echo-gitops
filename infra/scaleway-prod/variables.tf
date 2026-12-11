variable "project_id" {
  type        = string
  description = "The Scaleway project dembrane-prod: cluster, database, registry and everything else here. No default, so a plan cannot land in the wrong project by omission. If that project is not ready, pass the legacy id."
}

variable "legacy_project_id" {
  type        = string
  description = "The first project (eu-dembrane-web-prod). Holds the uploads bucket and the dembrane.com email domain, which are not recreated."
  default     = "c581992c-8cce-4c75-acef-2b2a1cc0aea9"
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
  description = "Full version: a minor-only version needs automatic upgrades, which are off until about 10 Jan."
  default     = "1.36.8"
}

variable "node_type" {
  type = string
  # DigitalOcean production runs s-4vcpu-8gb (4 vCPU, 8 GB), autoscaling 2 to 6. PRO2-XS is
  # amd64 (the images are amd64 only) with the same 4 vCPU and twice the memory.
  description = "Kapsule node type."
  default     = "PRO2-XS"
}

variable "pool_size" {
  type        = number
  description = "Requests on the cluster with monitoring and add-ons add up to about 9 CPUs; three PRO2-XS nodes cover that without waiting for the autoscaler."
  default     = 3
}

variable "pool_max_size" {
  type        = number
  description = "The organisation's quota for PRO2-XS in nl-ams-1 is 4; raise the quota before raising this."
  default     = 4
}

variable "db_node_type" {
  type = string
  # 4 vCPU and 16 GB with a standby. DigitalOcean production runs 2 vCPU and 4 GB, one node.
  description = "RDB node type."
  default     = "db-pro2-xs"
}

variable "db_volume_gb" {
  type        = number
  description = "Database volume in GB: three times the 49 GB production database held on 7 Dec. It can grow but not shrink."
  default     = 150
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
  default = "~/.kube/scaleway-prod.yaml"
}

variable "app_key_generation" {
  type        = number
  description = "Bump to replace the app's API key."
  default     = 2
}

variable "sam_key_generation" {
  type        = number
  description = "Bump to replace sam's Generative APIs key."
  default     = 1
}

# ---- copy host: temporary, for the database copy of the switch -----------------

variable "copyhost_enabled" {
  type        = bool
  description = "Creates dembrane-prod-copyhost on the production private network. On for the dry run and the switch, off again afterwards (kept until about 10 Jan for the reverse copy)."
  default     = false
}

variable "copyhost_type" {
  type        = string
  description = "Instance type of the copy host: 8 vCPU and 32 GB, so the dump and the restore each run with parallel jobs."
  default     = "PRO2-S"
}

variable "copyhost_ssh_public_key" {
  type        = string
  description = "SSH public key that may log in to the copy host. Required when copyhost_enabled is true."
  default     = null
}

variable "copyhost_ssh_cidrs" {
  type        = list(string)
  description = "Addresses that may reach the copy host on port 22. Required when copyhost_enabled is true."
  default     = []
}
