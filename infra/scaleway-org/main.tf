# Projects are made here, never by hand. A project is Scaleway's only access boundary: a key
# gets rights on a project, not on a cluster or a bucket, and a cluster or database cannot move
# between projects later.

resource "scaleway_account_project" "prod" {
  name        = "dembrane-prod"
  description = "Production: cluster, database, registry"
  lifecycle {
    prevent_destroy = true
  }
}

resource "scaleway_account_project" "staging" {
  name        = "dembrane-staging"
  description = "Staging"
  lifecycle {
    prevent_destroy = true
  }
}

resource "scaleway_account_project" "ops" {
  name        = "dembrane-ops"
  description = "Operations: hub Argo CD, central Grafana and Alertmanager"
  lifecycle {
    prevent_destroy = true
  }
}

# The identity infra/scaleway-prod runs as. Rights and key are separate steps: the application
# and its key exist after the first apply and can do nothing; rights follow with
# operator_rights_enabled = true.
resource "scaleway_iam_application" "prod_operator" {
  name        = "dembrane-prod-operator"
  description = "Applies infra/scaleway-prod"
  tags        = ["env=prod", "app=dembrane", "managed-by=terraform"]
}

resource "scaleway_iam_policy" "prod_operator" {
  count          = var.operator_rights_enabled ? 1 : 0
  name           = "dembrane-prod-operator"
  application_id = scaleway_iam_application.prod_operator.id

  rule {
    project_ids          = [scaleway_account_project.prod.id]
    permission_set_names = ["AllProductsFullAccess"]
  }
  # The bucket and the email domain stay in the legacy project and are imported there.
  rule {
    project_ids          = [var.legacy_project_id]
    permission_set_names = ["ObjectStorageFullAccess", "TransactionalEmailFullAccess"]
  }
  # Production's root creates its own applications and policies (runtime, mail, registry, CI).
  rule {
    organization_id      = var.organization_id
    permission_set_names = ["IAMManager"]
  }
}

resource "scaleway_iam_api_key" "prod_operator" {
  lifecycle {
    ignore_changes = [expires_at] # the organization sets the expiry; rotate before it passes
  }
  application_id     = scaleway_iam_application.prod_operator.id
  description        = "dembrane-prod-operator"
  default_project_id = scaleway_account_project.prod.id
}

resource "local_sensitive_file" "prod_operator" {
  filename        = "${pathexpand(var.secrets_dir)}/prod-operator.env"
  file_permission = "0600"
  content         = <<-EOT
    SCW_ACCESS_KEY=${scaleway_iam_api_key.prod_operator.access_key}
    SCW_SECRET_KEY=${scaleway_iam_api_key.prod_operator.secret_key}
    SCW_DEFAULT_PROJECT_ID=${scaleway_account_project.prod.id}
    SCW_DEFAULT_ORGANIZATION_ID=${var.organization_id}
  EOT
}

# The identity infra/scaleway-ops runs as, scoped strictly to the dembrane-ops project.
resource "scaleway_iam_application" "ops_operator" {
  name        = "dembrane-ops-operator"
  description = "Applies infra/scaleway-ops"
  tags        = ["env=ops", "app=dembrane", "managed-by=terraform"]
}

resource "scaleway_iam_policy" "ops_operator" {
  count          = var.ops_operator_rights_enabled ? 1 : 0
  name           = "dembrane-ops-operator"
  application_id = scaleway_iam_application.ops_operator.id

  rule {
    project_ids          = [scaleway_account_project.ops.id]
    permission_set_names = ["AllProductsFullAccess"]
  }
}

resource "scaleway_iam_api_key" "ops_operator" {
  lifecycle {
    ignore_changes = [expires_at]
  }
  application_id     = scaleway_iam_application.ops_operator.id
  description        = "dembrane-ops-operator"
  default_project_id = scaleway_account_project.ops.id
}

resource "local_sensitive_file" "ops_operator" {
  filename        = "${pathexpand(var.secrets_dir)}/ops-operator.env"
  file_permission = "0600"
  content         = <<-EOT
    SCW_ACCESS_KEY=${scaleway_iam_api_key.ops_operator.access_key}
    SCW_SECRET_KEY=${scaleway_iam_api_key.ops_operator.secret_key}
    SCW_DEFAULT_PROJECT_ID=${scaleway_account_project.ops.id}
    SCW_DEFAULT_ORGANIZATION_ID=${var.organization_id}
  EOT
}
