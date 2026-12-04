# Production email (dembrane.com) through Scaleway Transactional Email, from the move to
# Scaleway on. The domain lives in this project beside eu.dembrane.com and is verified (SPF
# include, DKIM, DMARC). Its DNS records are kept by hand in Cloudflare because the root SPF
# record is shared with Google Workspace and MailerLite. The app reads the key below as
# SCALEWAY_MAIL_SECRET_KEY with MAIL_PROVIDER=scaleway (helm/dembrane-web on prod-v3).

import {
  to = scaleway_tem_domain.root
  id = "fr-par/3af2646f-6ba4-4191-ad04-f7902492872c"
}

resource "scaleway_tem_domain" "root" {
  region     = "fr-par" # Transactional Email runs in Paris only
  name       = "dembrane.com"
  accept_tos = true
}

# Its own key, able to send email and nothing else, so a leaked production secret reaches no
# data and the EU app key can rotate without touching production.
resource "scaleway_iam_application" "prod_mail" {
  name        = "dembrane-prod-mail"
  description = "Production app: sends email as dembrane.com"
  tags        = local.tags
}

resource "scaleway_iam_policy" "prod_mail" {
  name           = "dembrane-prod-mail"
  application_id = scaleway_iam_application.prod_mail.id
  rule {
    project_ids          = [var.project_id]
    permission_set_names = ["TransactionalEmailEmailApiCreate"]
  }
}

resource "scaleway_iam_api_key" "prod_mail" {
  lifecycle {
    # The organization caps key lifetime at one year and sets the expiry itself.
    ignore_changes = [expires_at]
  }
  application_id     = scaleway_iam_application.prod_mail.id
  description        = "dembrane-prod-mail"
  default_project_id = var.project_id
}

resource "local_sensitive_file" "prod_mail" {
  filename        = "${local.secrets_dir}/prod-mail.env"
  file_permission = "0600"
  content         = <<-EOT
    SCALEWAY_MAIL_SECRET_KEY=${scaleway_iam_api_key.prod_mail.secret_key}
    SCALEWAY_MAIL_PROJECT_ID=${var.project_id}
  EOT
}
