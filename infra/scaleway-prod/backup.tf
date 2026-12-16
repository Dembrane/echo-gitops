# A nightly copy of the production database outside Amsterdam.
#
# The automatic daily backups of this instance are Block Storage snapshots, and Scaleway keeps
# snapshots in the instance's own region only, so without this every copy of production sits in
# nl-ams. Logical backups made through the API are stored in another region (the instance has
# backup_same_region = false), but Scaleway has no schedule for them, so a Serverless Job in Paris
# requests one each night, as Scaleway's own tutorial does. Each copy expires after 14 days.
#
# Restore: a logical backup restores into an instance in nl-ams with `scw rdb backup restore`; to
# rebuild in another region, export it (`scw rdb backup export`) and pg_restore the dump.
#
# The key can only be RelationalDatabasesFullAccess (Scaleway has no backup-only permission), so it
# lives in Secret Manager and only this job reads it. The organisation sets an expiry on API keys:
# rotate it by bumping `db_backup_key_generation` before it passes, or the job starts failing. The
# on-call check alerts when the newest off-region copy is older than a day.

variable "db_backup_key_generation" {
  type        = number
  default     = 1
  description = "Bump to rotate the database backup job's API key."
}

resource "scaleway_iam_application" "db_backup" {
  name        = "dembrane-prod-db-backup"
  description = "Nightly off-region logical backup of the production database"
  tags        = local.tags
}

resource "scaleway_iam_policy" "db_backup" {
  name           = "dembrane-prod-db-backup"
  application_id = scaleway_iam_application.db_backup.id
  rule {
    project_ids          = [var.project_id]
    permission_set_names = ["RelationalDatabasesFullAccess"]
  }
}

resource "terraform_data" "db_backup_key_generation" {
  input = var.db_backup_key_generation
}

resource "scaleway_iam_api_key" "db_backup" {
  lifecycle {
    replace_triggered_by = [terraform_data.db_backup_key_generation]
    ignore_changes       = [expires_at] # the organization sets the expiry; rotate before it passes
  }
  application_id     = scaleway_iam_application.db_backup.id
  description        = "dembrane-prod-db-backup generation ${var.db_backup_key_generation}"
  default_project_id = var.project_id
}

resource "scaleway_secret" "db_backup_key" {
  region      = "fr-par"
  project_id  = var.project_id
  name        = "dembrane-prod-db-backup-key"
  description = "Secret key of dembrane-prod-db-backup, read by the nightly backup job"
  tags        = local.tags
}

resource "scaleway_secret_version" "db_backup_key" {
  region      = "fr-par"
  secret_id   = scaleway_secret.db_backup_key.id
  description = "generation ${var.db_backup_key_generation}"
  data        = scaleway_iam_api_key.db_backup.secret_key
}

resource "scaleway_job_definition" "db_backup" {
  region                 = "fr-par"
  project_id             = var.project_id
  name                   = "dembrane-prod-db-backup"
  description            = "Nightly logical backup of the production database, stored outside nl-ams"
  image_uri              = "scaleway/cli:v2.68.0"
  cpu_limit              = 140
  memory_limit           = 256
  local_storage_capacity = 1000
  timeout                = "3h"

  # The image's entrypoint is scw. --wait keeps the run open until the backup is ready, so a
  # backup that fails shows as a failed run. 03:30 is the quietest hour on production.
  args = [
    "rdb", "backup", "create",
    "instance-id=${split("/", scaleway_rdb_instance.main.id)[1]}",
    "database-name=${scaleway_rdb_database.app.name}",
    "name=nightly-off-region",
    "expires-at=+14d",
    "region=${var.region}",
    "--wait",
  ]

  env = {
    SCW_ACCESS_KEY              = scaleway_iam_api_key.db_backup.access_key
    SCW_DEFAULT_ORGANIZATION_ID = scaleway_iam_application.db_backup.organization_id
    SCW_DEFAULT_PROJECT_ID      = var.project_id
  }

  secret_reference {
    secret_id      = scaleway_secret.db_backup_key.id
    secret_version = "latest"
    environment    = "SCW_SECRET_KEY"
  }

  cron {
    schedule = "30 3 * * *"
    timezone = "Europe/Amsterdam"
  }

  depends_on = [scaleway_secret_version.db_backup_key, scaleway_iam_policy.db_backup]
}
