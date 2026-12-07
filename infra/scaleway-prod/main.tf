# Production on Scaleway: its own state, its own resources, nothing shared with infra/scaleway
# (the EU instance). Email and the image registry are in the files that production's email and
# registry changes add to infra/scaleway; the uploads bucket below was made by hand first.

locals {
  tags = [var.tag]
}

# ---- network ----------------------------------------------------------------

resource "scaleway_vpc" "main" {
  region = var.region
  name   = "dembrane-prod"
  tags   = local.tags
}

resource "scaleway_vpc_private_network" "main" {
  region = var.region
  name   = "dembrane-prod"
  vpc_id = scaleway_vpc.main.id
  tags   = local.tags
}

# ---- kubernetes -------------------------------------------------------------

resource "scaleway_k8s_cluster" "main" {
  region                      = var.region
  name                        = "dembrane-prod"
  type                        = "kapsule"
  version                     = var.k8s_version
  cni                         = "cilium"
  private_network_id          = scaleway_vpc_private_network.main.id
  delete_additional_resources = false # a destroy must not take the load balancer or volumes with it
  tags                        = local.tags

  auto_upgrade {
    enable                        = true
    maintenance_window_start_hour = 2
    maintenance_window_day        = "sunday"
  }
}

resource "scaleway_k8s_pool" "main" {
  cluster_id          = scaleway_k8s_cluster.main.id
  name                = "main"
  node_type           = var.node_type
  zone                = var.zone
  size                = var.pool_size
  min_size            = var.pool_size
  max_size            = var.pool_max_size
  autoscaling         = true
  autohealing         = true
  wait_for_pool_ready = true
  tags                = local.tags
}

# The fixed public address of the ingress load balancer. DNS points here on the switch night.
resource "scaleway_lb_ip" "ingress" {
  zone = var.zone
  tags = local.tags

  lifecycle {
    prevent_destroy = true
  }
}

# ---- postgres ---------------------------------------------------------------

resource "random_password" "db" {
  length           = 40
  special          = true
  override_special = "-_"
  min_special      = 1
  min_upper        = 1
  min_lower        = 1
  min_numeric      = 1
}

resource "scaleway_rdb_instance" "main" {
  region                    = var.region
  name                      = "dembrane-prod"
  engine                    = "PostgreSQL-16"
  node_type                 = var.db_node_type
  is_ha_cluster             = true # a standby takes over if the primary fails
  user_name                 = "dembrane_admin"
  password                  = random_password.db.result
  volume_type               = "sbs_5k"
  volume_size_in_gb         = var.db_volume_gb
  disable_backup            = false
  backup_schedule_retention = 14
  tags                      = local.tags

  private_network {
    pn_id       = scaleway_vpc_private_network.main.id
    enable_ipam = true
  }

  lifecycle {
    prevent_destroy = true
  }
}

resource "scaleway_rdb_database" "app" {
  region      = var.region
  instance_id = scaleway_rdb_instance.main.id
  name        = "dembrane"
}

resource "scaleway_rdb_privilege" "admin" {
  region        = var.region
  instance_id   = scaleway_rdb_instance.main.id
  user_name     = scaleway_rdb_instance.main.user_name
  database_name = scaleway_rdb_database.app.name
  permission    = "all"
}

# The runtime login: the migrate job runs as dembrane_admin and grants this role its data
# rights, so the app itself cannot change the schema.
resource "random_password" "db_app" {
  length           = 40
  special          = true
  override_special = "-_"
  min_special      = 1
  min_upper        = 1
  min_lower        = 1
  min_numeric      = 1
}

resource "scaleway_rdb_user" "app" {
  region      = var.region
  instance_id = scaleway_rdb_instance.main.id
  name        = "echo_app"
  password    = random_password.db_app.result
  is_admin    = false
}

resource "scaleway_rdb_privilege" "app" {
  # Shows "custom" once the migrate job grants more; the privilege only has to give CONNECT.
  lifecycle {
    ignore_changes = [permission]
  }
  region        = var.region
  instance_id   = scaleway_rdb_instance.main.id
  user_name     = scaleway_rdb_user.app.name
  database_name = scaleway_rdb_database.app.name
  permission    = "readwrite"
}

resource "random_password" "db_grafana" {
  length           = 40
  special          = true
  override_special = "-_"
  min_special      = 1
  min_upper        = 1
  min_lower        = 1
  min_numeric      = 1
}

resource "scaleway_rdb_user" "grafana" {
  region      = var.region
  instance_id = scaleway_rdb_instance.main.id
  name        = "grafana_obs"
  password    = random_password.db_grafana.result
  is_admin    = false
}

resource "scaleway_rdb_privilege" "grafana" {
  lifecycle {
    ignore_changes = [permission]
  }
  region        = var.region
  instance_id   = scaleway_rdb_instance.main.id
  user_name     = scaleway_rdb_user.grafana.name
  database_name = scaleway_rdb_database.app.name
  permission    = "readonly"
}

# The public endpoint accepts nobody; the app reaches the database over the private network.
resource "scaleway_rdb_acl" "main" {
  region      = var.region
  instance_id = scaleway_rdb_instance.main.id
  acl_rules {
    ip          = "192.0.2.1/32"
    description = "placeholder: public access closed"
  }
}

# ---- object storage -----------------------------------------------------------

# Made by hand and already being filled: imported, never recreated. prevent_destroy keeps a
# later edit from emptying it.
import {
  to = scaleway_object_bucket.uploads
  id = "nl-ams/dembrane-prod-uploads"
}

resource "scaleway_object_bucket" "uploads" {
  region = var.region
  name   = "dembrane-prod-uploads"
  tags   = { env = var.tag }

  cors_rule {
    allowed_origins = var.cors_origins
    allowed_methods = ["GET", "PUT", "POST", "HEAD", "DELETE"]
    allowed_headers = ["*"]
    expose_headers  = ["ETag"]
    max_age_seconds = 3600
  }

  lifecycle {
    prevent_destroy = true
  }
}
