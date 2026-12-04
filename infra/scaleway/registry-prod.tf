# Production's images on Scaleway: a private namespace in Amsterdam, apart from the EU instance's,
# which receives an image for every commit to main and may get a cleanup policy that must never
# reach a release production runs. Dembrane/echo's release job (70-deploy-prod) copies each
# release here by digest, with the CI key in iam.tf, which already has registry write in this
# project.

resource "scaleway_registry_namespace" "prod" {
  region      = var.region
  name        = "dembrane-prod"
  description = "Production release images"
  is_public   = false
}

# The production cluster's pull key: reads images and nothing else, so the docker-registry
# Secret in the cluster reaches no data.
resource "scaleway_iam_application" "prod_pull" {
  name        = "dembrane-prod-registry-pull"
  description = "Production cluster: pulls release images"
  tags        = local.tags
}

resource "scaleway_iam_policy" "prod_pull" {
  name           = "dembrane-prod-registry-pull"
  application_id = scaleway_iam_application.prod_pull.id
  rule {
    project_ids          = [var.project_id]
    permission_set_names = ["ContainerRegistryReadOnly"]
  }
}

resource "scaleway_iam_api_key" "prod_pull" {
  lifecycle {
    # The organization caps key lifetime at one year and sets the expiry itself.
    ignore_changes = [expires_at]
  }
  application_id     = scaleway_iam_application.prod_pull.id
  description        = "dembrane-prod-registry-pull"
  default_project_id = var.project_id
}

# Sealed into the production cluster as the docker-registry Secret scw-registry-secret in
# namespace dembrane-web-prod (user nologin, password the secret key).
resource "local_sensitive_file" "prod_pull" {
  filename        = "${local.secrets_dir}/prod-registry.env"
  file_permission = "0600"
  content         = <<-EOT
    REGISTRY=${scaleway_registry_namespace.prod.endpoint}
    REGISTRY_USER=nologin
    REGISTRY_PASSWORD=${scaleway_iam_api_key.prod_pull.secret_key}
  EOT
}
