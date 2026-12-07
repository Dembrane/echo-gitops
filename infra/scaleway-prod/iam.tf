# The keys production's app runs with: objects and models, nothing that changes infrastructure.
# The application belongs to the organisation; its rules name the two projects. Models are in
# the production project, objects stay in the legacy project with the bucket.
# Object Storage writes only work when a key's default project is the bucket's project, so the
# storage key has the legacy project as default and the model key (app) the production one.
# Rotation: bump `app_key_generation` and apply; the plan replaces the model key.

resource "scaleway_iam_application" "app" {
  name        = "dembrane-prod-app"
  description = "Runtime key of production: objects and models"
  tags        = local.tags
}

resource "scaleway_iam_policy" "app" {
  name           = "dembrane-prod-app"
  application_id = scaleway_iam_application.app.id
  rule {
    project_ids          = [var.project_id]
    permission_set_names = ["GenerativeApisModelAccess"]
  }
  rule {
    project_ids = [var.legacy_project_id]
    permission_set_names = [
      "ObjectStorageBucketsRead",
      "ObjectStorageObjectsRead",
      "ObjectStorageObjectsWrite",
      "ObjectStorageObjectsDelete",
    ]
  }
}

resource "terraform_data" "app_key_generation" {
  input = var.app_key_generation
}

resource "scaleway_iam_api_key" "app" {
  lifecycle {
    replace_triggered_by = [terraform_data.app_key_generation]
    ignore_changes       = [expires_at] # the organization sets the expiry; rotate before it passes
  }
  application_id     = scaleway_iam_application.app.id
  description        = "dembrane-prod-app generation ${var.app_key_generation}"
  default_project_id = var.project_id
}

resource "local_sensitive_file" "app" {
  filename        = "${local.secrets_dir}/app.env"
  file_permission = "0600"
  content         = <<-EOT
    SCW_APP_ACCESS_KEY=${scaleway_iam_api_key.app.access_key}
    SCW_APP_SECRET_KEY=${scaleway_iam_api_key.app.secret_key}
  EOT
}

# The key for object storage: default project is the one that holds the bucket, until the bucket
# moves to the production project.
resource "scaleway_iam_api_key" "storage" {
  lifecycle {
    ignore_changes = [expires_at] # the organization sets the expiry; rotate before it passes
  }
  application_id     = scaleway_iam_application.app.id
  description        = "dembrane-prod-app objects"
  default_project_id = var.legacy_project_id
}

resource "local_sensitive_file" "storage" {
  filename        = "${local.secrets_dir}/storage.env"
  file_permission = "0600"
  content         = <<-EOT
    SCW_STORAGE_ACCESS_KEY=${scaleway_iam_api_key.storage.access_key}
    SCW_STORAGE_SECRET_KEY=${scaleway_iam_api_key.storage.secret_key}
  EOT
}
