# Production email (dembrane.com) through Scaleway Transactional Email. The domain was created
# in the legacy project and is verified (SPF include, DKIM, DMARC), so it is imported there, not
# recreated. Its DNS records are kept by hand in Cloudflare because the root SPF record is shared
# with Google Workspace and MailerLite. The app reads the key below as SCALEWAY_MAIL_SECRET_KEY
# with MAIL_PROVIDER=scaleway.

import {
  to = scaleway_tem_domain.root
  id = "fr-par/3af2646f-6ba4-4191-ad04-f7902492872c"
}

resource "scaleway_tem_domain" "root" {
  project_id = var.legacy_project_id
  region     = "fr-par" # Transactional Email runs in Paris only
  name       = "dembrane.com"
  accept_tos = true
}

# Its own key, able to send email and nothing else, so a leaked production secret reaches no
# data and the EU app key can rotate without touching production.
resource "scaleway_iam_application" "mail" {
  name        = "dembrane-prod-mail"
  description = "Production app: sends email as dembrane.com"
  tags        = local.tags
}

resource "scaleway_iam_policy" "mail" {
  name           = "dembrane-prod-mail"
  application_id = scaleway_iam_application.mail.id
  rule {
    project_ids          = [var.legacy_project_id]
    permission_set_names = ["TransactionalEmailEmailApiCreate"]
  }
}

resource "scaleway_iam_api_key" "mail" {
  lifecycle {
    ignore_changes = [expires_at] # the organization sets the expiry; rotate before it passes
  }
  application_id     = scaleway_iam_application.mail.id
  description        = "dembrane-prod-mail"
  default_project_id = var.legacy_project_id
}

resource "local_sensitive_file" "mail" {
  filename        = "${local.secrets_dir}/mail.env"
  file_permission = "0600"
  content         = <<-EOT
    SCALEWAY_MAIL_SECRET_KEY=${scaleway_iam_api_key.mail.secret_key}
    SCALEWAY_MAIL_PROJECT_ID=${var.legacy_project_id}
  EOT
}
