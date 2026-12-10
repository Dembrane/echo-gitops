terraform {
  required_version = ">= 1.10.0" # use_lockfile on the s3 backend

  required_providers {
    scaleway = {
      source  = "scaleway/scaleway"
      version = "2.86.0" # exact, as in infra/scaleway-org
    }
    local = {
      source  = "hashicorp/local"
      version = "2.9.1"
    }
  }

  # Its own state, apart from infra/scaleway-org: adding the ops project and the staging and ops
  # identities never rewrites the state that holds production's project and operator.
  backend "s3" {
    bucket       = "dembrane-org-tfstate"
    key          = "operators/terraform.tfstate"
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
