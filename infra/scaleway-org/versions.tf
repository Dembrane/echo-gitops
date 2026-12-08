terraform {
  required_version = ">= 1.10.0" # use_lockfile on the s3 backend

  required_providers {
    scaleway = {
      source  = "scaleway/scaleway"
      version = "2.86.0" # exact, as in infra/scaleway
    }
    local = {
      source  = "hashicorp/local"
      version = "2.9.1"
    }
  }

  # Its own state, apart from the EU instance and production: this root holds the
  # organisation's projects and the operator identity that production's root runs as.
  backend "s3" {
    bucket       = "dembrane-org-tfstate"
    key          = "org/terraform.tfstate"
    region       = "fr-par"
    use_lockfile = true
    endpoints = {
      s3 = "https://s3.fr-par.scw.cloud"
    }
    skip_credentials_validation = true
    skip_region_validation      = true
    skip_requesting_account_id  = true
    skip_metadata_api_check     = true
    skip_s3_checksum            = true
  }
}

provider "scaleway" {
  organization_id = var.organization_id
  project_id      = var.legacy_project_id
}
