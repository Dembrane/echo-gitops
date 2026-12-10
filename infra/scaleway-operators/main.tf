# Projects and identities for the ops cluster and for staging. Each environment's operator can
# change its own project and nothing else; the keys the staging app and CI use are made here too,
# so the staging operator needs no IAM rights.

locals {
  ops_dir     = pathexpand(var.secrets_dir_ops)
  staging_dir = pathexpand(var.secrets_dir_staging)
}

resource "scaleway_account_project" "ops" {
  name        = "dembrane-ops"
  description = "Operations: hub Argo CD, central Grafana and Alertmanager"
  lifecycle {
    prevent_destroy = true
  }
}

# ---- operators ----------------------------------------------------------------

resource "scaleway_iam_application" "ops_operator" {
  name        = "dembrane-ops-operator"
  description = "Applies infra/scaleway-ops"
  tags        = ["env=ops", "app=dembrane", "managed-by=terraform"]
}

resource "scaleway_iam_policy" "ops_operator" {
  name           = "dembrane-ops-operator"
  application_id = scaleway_iam_application.ops_operator.id
  rule {
    project_ids          = [scaleway_account_project.ops.id]
    permission_set_names = ["AllProductsFullAccess"]
  }
}

resource "scaleway_iam_api_key" "ops_operator" {
  lifecycle {
    ignore_changes = [expires_at] # the organization sets the expiry; rotate before it passes
  }
  application_id     = scaleway_iam_application.ops_operator.id
  description        = "dembrane-ops-operator"
  default_project_id = scaleway_account_project.ops.id
}

resource "local_sensitive_file" "ops_operator" {
  filename        = "${local.ops_dir}/operator.env"
  file_permission = "0600"
  content         = <<-EOT
    SCW_ACCESS_KEY=${scaleway_iam_api_key.ops_operator.access_key}
    SCW_SECRET_KEY=${scaleway_iam_api_key.ops_operator.secret_key}
    SCW_DEFAULT_PROJECT_ID=${scaleway_account_project.ops.id}
    SCW_DEFAULT_ORGANIZATION_ID=${var.organization_id}
  EOT
}

resource "scaleway_iam_application" "staging_operator" {
  name        = "dembrane-staging-operator"
  description = "Applies infra/scaleway-staging"
  tags        = ["env=staging", "app=dembrane", "managed-by=terraform"]
}

resource "scaleway_iam_policy" "staging_operator" {
  name           = "dembrane-staging-operator"
  application_id = scaleway_iam_application.staging_operator.id
  rule {
    project_ids          = [var.staging_project_id]
    permission_set_names = ["AllProductsFullAccess"]
  }
}

resource "scaleway_iam_api_key" "staging_operator" {
  lifecycle {
    ignore_changes = [expires_at]
  }
  application_id     = scaleway_iam_application.staging_operator.id
  description        = "dembrane-staging-operator"
  default_project_id = var.staging_project_id
}

resource "local_sensitive_file" "staging_operator" {
  filename        = "${local.staging_dir}/operator.env"
  file_permission = "0600"
  content         = <<-EOT
    SCW_ACCESS_KEY=${scaleway_iam_api_key.staging_operator.access_key}
    SCW_SECRET_KEY=${scaleway_iam_api_key.staging_operator.secret_key}
    SCW_DEFAULT_PROJECT_ID=${var.staging_project_id}
    SCW_DEFAULT_ORGANIZATION_ID=${var.organization_id}
  EOT
}

# ---- staging runtime, CI and pull keys ------------------------------------------

# What staging's app runs with: its own bucket and models, in the staging project only.
resource "scaleway_iam_application" "staging_app" {
  name        = "dembrane-staging-app"
  description = "Runtime key of staging: objects and models"
  tags        = ["env=staging", "app=dembrane", "managed-by=terraform"]
}

resource "scaleway_iam_policy" "staging_app" {
  name           = "dembrane-staging-app"
  application_id = scaleway_iam_application.staging_app.id
  rule {
    project_ids = [var.staging_project_id]
    permission_set_names = [
      "GenerativeApisModelAccess",
      "ObjectStorageBucketsRead",
      "ObjectStorageObjectsRead",
      "ObjectStorageObjectsWrite",
      "ObjectStorageObjectsDelete",
    ]
  }
}

resource "scaleway_iam_api_key" "staging_app" {
  lifecycle {
    ignore_changes = [expires_at]
  }
  application_id     = scaleway_iam_application.staging_app.id
  description        = "dembrane-staging-app"
  default_project_id = var.staging_project_id
}

resource "local_sensitive_file" "staging_app" {
  filename        = "${local.staging_dir}/app.env"
  file_permission = "0600"
  content         = <<-EOT
    SCW_APP_ACCESS_KEY=${scaleway_iam_api_key.staging_app.access_key}
    SCW_APP_SECRET_KEY=${scaleway_iam_api_key.staging_app.secret_key}
  EOT
}

# CI pushes every main commit here (Dembrane/echo secret SCW_STAGING_REGISTRY_KEY) and prunes old
# tags. Registry rights in the staging project only, so it cannot reach production's images.
resource "scaleway_iam_application" "staging_ci" {
  name        = "dembrane-staging-ci"
  description = "CI: pushes main images to the staging registry and prunes old ones"
  tags        = ["env=staging", "app=dembrane", "managed-by=terraform"]
}

resource "scaleway_iam_policy" "staging_ci" {
  name           = "dembrane-staging-ci"
  application_id = scaleway_iam_application.staging_ci.id
  rule {
    project_ids          = [var.staging_project_id]
    permission_set_names = ["ContainerRegistryFullAccess"]
  }
}

resource "scaleway_iam_api_key" "staging_ci" {
  lifecycle {
    ignore_changes = [expires_at]
  }
  application_id     = scaleway_iam_application.staging_ci.id
  description        = "dembrane-staging-ci registry push"
  default_project_id = var.staging_project_id
}

resource "local_sensitive_file" "staging_ci" {
  filename        = "${local.staging_dir}/ci.env"
  file_permission = "0600"
  content         = <<-EOT
    SCW_STAGING_CI_ACCESS_KEY=${scaleway_iam_api_key.staging_ci.access_key}
    SCW_STAGING_CI_SECRET_KEY=${scaleway_iam_api_key.staging_ci.secret_key}
  EOT
}

# Read-only: the staging cluster pulls with it, and a release reads the staging image with it
# before copying it into production's namespace with production's own CI key.
resource "scaleway_iam_application" "staging_registry_pull" {
  name        = "dembrane-staging-registry-pull"
  description = "Reads staging images: the staging cluster and the release copy"
  tags        = ["env=staging", "app=dembrane", "managed-by=terraform"]
}

resource "scaleway_iam_policy" "staging_registry_pull" {
  name           = "dembrane-staging-registry-pull"
  application_id = scaleway_iam_application.staging_registry_pull.id
  rule {
    project_ids          = [var.staging_project_id]
    permission_set_names = ["ContainerRegistryReadOnly"]
  }
}

resource "scaleway_iam_api_key" "staging_registry_pull" {
  lifecycle {
    ignore_changes = [expires_at]
  }
  application_id     = scaleway_iam_application.staging_registry_pull.id
  description        = "dembrane-staging-registry-pull"
  default_project_id = var.staging_project_id
}

resource "local_sensitive_file" "staging_registry_pull" {
  filename        = "${local.staging_dir}/registry-pull.env"
  file_permission = "0600"
  content         = <<-EOT
    REGISTRY=rg.nl-ams.scw.cloud/dembrane-staging
    REGISTRY_USER=nologin
    REGISTRY_PASSWORD=${scaleway_iam_api_key.staging_registry_pull.secret_key}
  EOT
}

# Staging's mail key: sends through Scaleway Transactional Email from the verified dembrane.com
# domain, which lives in the legacy project. Send only, like production's. Staging's app drops
# every recipient outside MAIL_ALLOWED_RECIPIENTS (values-staging.yaml) before it calls the API.
resource "scaleway_iam_application" "staging_mail" {
  name        = "dembrane-staging-mail"
  description = "Staging: sends email to the team only"
  tags        = ["env=staging", "app=dembrane", "managed-by=terraform"]
}

resource "scaleway_iam_policy" "staging_mail" {
  name           = "dembrane-staging-mail"
  application_id = scaleway_iam_application.staging_mail.id
  rule {
    project_ids          = [var.legacy_project_id]
    permission_set_names = ["TransactionalEmailEmailApiCreate"]
  }
}

resource "scaleway_iam_api_key" "staging_mail" {
  lifecycle {
    ignore_changes = [expires_at]
  }
  application_id     = scaleway_iam_application.staging_mail.id
  description        = "dembrane-staging-mail"
  default_project_id = var.legacy_project_id
}

resource "local_sensitive_file" "staging_mail" {
  filename        = "${local.staging_dir}/mail.env"
  file_permission = "0600"
  content         = <<-EOT
    SCALEWAY_MAIL_SECRET_KEY=${scaleway_iam_api_key.staging_mail.secret_key}
    SCALEWAY_MAIL_PROJECT_ID=${var.legacy_project_id}
  EOT
}
