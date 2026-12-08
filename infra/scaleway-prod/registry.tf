# Production's images: a private namespace in Amsterdam, apart from the EU instance's, which
# receives an image for every commit to main. Dembrane/echo's release job copies each release
# here by digest with the CI key below, which can write images in this project and nothing else.

resource "scaleway_registry_namespace" "main" {
  region      = var.region
  name        = "dembrane-prod"
  description = "Production release images"
  is_public   = false
}

# The production cluster's pull key: reads images and nothing else.
resource "scaleway_iam_application" "registry_pull" {
  name        = "dembrane-prod-registry-pull"
  description = "Production cluster: pulls release images"
  tags        = local.tags
}

resource "scaleway_iam_policy" "registry_pull" {
  name           = "dembrane-prod-registry-pull"
  application_id = scaleway_iam_application.registry_pull.id
  rule {
    project_ids          = [var.project_id]
    permission_set_names = ["ContainerRegistryReadOnly"]
  }
}

resource "scaleway_iam_api_key" "registry_pull" {
  lifecycle {
    ignore_changes = [expires_at] # the organization sets the expiry; rotate before it passes
  }
  application_id     = scaleway_iam_application.registry_pull.id
  description        = "dembrane-prod-registry-pull"
  default_project_id = var.project_id
}

# Sealed into the production cluster as the docker-registry Secret scw-registry-secret in
# namespace dembrane-web-prod (user nologin, password the secret key).
resource "local_sensitive_file" "registry_pull" {
  filename        = "${local.secrets_dir}/registry-pull.env"
  file_permission = "0600"
  content         = <<-EOT
    REGISTRY=${scaleway_registry_namespace.main.endpoint}
    REGISTRY_USER=nologin
    REGISTRY_PASSWORD=${scaleway_iam_api_key.registry_pull.secret_key}
  EOT
}

# The key CI pushes release images with (Dembrane/echo, secret SCW_PROD_REGISTRY_KEY): registry
# write in this project and nothing else, so it cannot reach the EU registry or any data.
resource "scaleway_iam_application" "ci" {
  name        = "dembrane-prod-ci"
  description = "CI: pushes release images to the production registry"
  tags        = local.tags
}

resource "scaleway_iam_policy" "ci" {
  name           = "dembrane-prod-ci"
  application_id = scaleway_iam_application.ci.id
  rule {
    project_ids          = [var.project_id]
    permission_set_names = ["ContainerRegistryFullAccess"]
  }
}

resource "scaleway_iam_api_key" "ci" {
  lifecycle {
    ignore_changes = [expires_at] # the organization sets the expiry; rotate before it passes
  }
  application_id     = scaleway_iam_application.ci.id
  description        = "dembrane-prod-ci registry push"
  default_project_id = var.project_id
}

resource "local_sensitive_file" "ci" {
  filename        = "${local.secrets_dir}/ci.env"
  file_permission = "0600"
  content         = <<-EOT
    SCW_CI_ACCESS_KEY=${scaleway_iam_api_key.ci.access_key}
    SCW_CI_SECRET_KEY=${scaleway_iam_api_key.ci.secret_key}
  EOT
}
