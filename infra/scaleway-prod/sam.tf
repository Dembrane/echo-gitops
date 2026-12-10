# sam (Slack assistant) resources on the Scaleway production stack:
#   - sam_obs database and writer login on the production PostgreSQL 16 instance (replaces the
#     staging Cloud SQL copy on GCP so Grafana reads sam observability over the private network).
#   - dembrane-prod-sam IAM application and API key with GenerativeApisModelAccess only, kept
#     apart from dembrane-prod-app so model keys rotate and audit independently.
#   - dembrane-prod-sam-ci IAM application and API key with ContainerRegistryFullAccess on this
#     project only, for Dembrane/agent CI image pushes to the dembrane-prod registry namespace.

# ---- sam_obs database -------------------------------------------------------

resource "scaleway_rdb_database" "sam_obs" {
  region      = var.region
  instance_id = scaleway_rdb_instance.main.id
  name        = "sam_obs"
}

resource "scaleway_rdb_privilege" "sam_obs_admin" {
  region        = var.region
  instance_id   = scaleway_rdb_instance.main.id
  user_name     = scaleway_rdb_instance.main.user_name
  database_name = scaleway_rdb_database.sam_obs.name
  permission    = "all"
}

resource "random_password" "db_sam_obs" {
  length           = 40
  special          = true
  override_special = "-_"
  min_special      = 1
  min_upper        = 1
  min_lower        = 1
  min_numeric      = 1
}

resource "scaleway_rdb_user" "sam_obs_writer" {
  region      = var.region
  instance_id = scaleway_rdb_instance.main.id
  name        = "sam_obs_writer"
  password    = random_password.db_sam_obs.result
  is_admin    = false
}

resource "scaleway_rdb_privilege" "sam_obs_writer" {
  region        = var.region
  instance_id   = scaleway_rdb_instance.main.id
  user_name     = scaleway_rdb_user.sam_obs_writer.name
  database_name = scaleway_rdb_database.sam_obs.name
  permission    = "all"
}

# ---- sam runtime IAM (Generative APIs only) ---------------------------------

resource "scaleway_iam_application" "sam" {
  name        = "dembrane-prod-sam"
  description = "Runtime key for sam: Scaleway Generative APIs only"
  tags        = local.tags
}

resource "scaleway_iam_policy" "sam" {
  name           = "dembrane-prod-sam"
  application_id = scaleway_iam_application.sam.id
  rule {
    project_ids          = [var.project_id]
    permission_set_names = ["GenerativeApisModelAccess"]
  }
}

resource "terraform_data" "sam_key_generation" {
  input = var.sam_key_generation
}

resource "scaleway_iam_api_key" "sam" {
  lifecycle {
    replace_triggered_by = [terraform_data.sam_key_generation]
    ignore_changes       = [expires_at] # the organization sets the expiry; rotate before it passes
  }
  application_id     = scaleway_iam_application.sam.id
  description        = "dembrane-prod-sam generation ${var.sam_key_generation}"
  default_project_id = var.project_id
}

resource "local_sensitive_file" "sam" {
  filename        = "${local.secrets_dir}/sam.env"
  file_permission = "0600"
  content         = <<-EOT
    SCW_SAM_ACCESS_KEY=${scaleway_iam_api_key.sam.access_key}
    SCW_SAM_SECRET_KEY=${scaleway_iam_api_key.sam.secret_key}
    SCW_DEFAULT_PROJECT_ID=${var.project_id}
    SAM_OBS_DB_HOST=${local.db_host}
    SAM_OBS_DB_PORT=${local.db_port}
    SAM_OBS_DB_NAME=${scaleway_rdb_database.sam_obs.name}
    SAM_OBS_DB_USER=${scaleway_rdb_user.sam_obs_writer.name}
    SAM_OBS_DB_PASSWORD=${random_password.db_sam_obs.result}
    SAM_OBS_DATABASE_URL=postgres://${scaleway_rdb_user.sam_obs_writer.name}:${random_password.db_sam_obs.result}@${local.db_host}:${local.db_port}/${scaleway_rdb_database.sam_obs.name}?sslmode=require
  EOT
}

# ---- sam CI IAM (registry push only) ----------------------------------------

resource "scaleway_iam_application" "sam_ci" {
  name        = "dembrane-prod-sam-ci"
  description = "CI: pushes sam release images to the production registry"
  tags        = local.tags
}

resource "scaleway_iam_policy" "sam_ci" {
  name           = "dembrane-prod-sam-ci"
  application_id = scaleway_iam_application.sam_ci.id
  rule {
    project_ids          = [var.project_id]
    permission_set_names = ["ContainerRegistryFullAccess"]
  }
}

resource "scaleway_iam_api_key" "sam_ci" {
  lifecycle {
    ignore_changes = [expires_at] # the organization sets the expiry; rotate before it passes
  }
  application_id     = scaleway_iam_application.sam_ci.id
  description        = "dembrane-prod-sam-ci registry push"
  default_project_id = var.project_id
}

resource "local_sensitive_file" "sam_ci" {
  filename        = "${local.secrets_dir}/sam-ci.env"
  file_permission = "0600"
  content         = <<-EOT
    SCW_SAM_CI_ACCESS_KEY=${scaleway_iam_api_key.sam_ci.access_key}
    SCW_SAM_CI_SECRET_KEY=${scaleway_iam_api_key.sam_ci.secret_key}
  EOT
}
