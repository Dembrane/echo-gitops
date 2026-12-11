# Production on Scaleway: its own state, its own resources, nothing shared with infra/scaleway
# (the EU instance). A state holds only the resources of its own environment. The uploads bucket
# and the dembrane.com email domain were made in the legacy project first and are imported
# there (bucket below, mail.tf); everything else lives in var.project_id.

locals {
  tags = ["env=prod", "app=dembrane", "managed-by=terraform", "region=${var.region}"]
  bucket_tags = {
    env          = "prod"
    app          = "dembrane"
    "managed-by" = "terraform"
    region       = var.region
  }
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

  # Off until about 10 Jan: the Sunday window falls two days after the switch. Upgrade by hand
  # or turn this back on after DigitalOcean is gone.
  auto_upgrade {
    enable                        = false
    maintenance_window_start_hour = 2
    maintenance_window_day        = "sunday"
  }

  lifecycle {
    prevent_destroy = true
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

# Nodes with 40 GB root disks. The first pool's 18 GB disks filled to 79% on move night
# (11 Dec 2026) from cached release images; workloads move here and "main" is removed after.
resource "scaleway_k8s_pool" "main_40g" {
  cluster_id             = scaleway_k8s_cluster.main.id
  name                   = "main-40g"
  node_type              = var.node_type
  zone                   = var.zone
  size                   = var.pool_size
  min_size               = var.pool_size
  max_size               = var.pool_max_size
  autoscaling            = true
  autohealing            = true
  root_volume_size_in_gb = 40
  wait_for_pool_ready    = true
  tags                   = local.tags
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
  encryption_at_rest        = true # only settable at creation
  tags                      = local.tags

  # The engine default is 100; the app's own budget is 127 at full scale before Grafana and sam.
  settings = {
    max_connections = "300"
  }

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

# Grafana's and sam's read-only logins are created in SQL by the database copy script, not
# here: logins made through Scaleway cannot be given read-only mode and time limits.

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
  id = "nl-ams/dembrane-prod-uploads@${var.legacy_project_id}"
}

resource "scaleway_object_bucket" "uploads" {
  project_id = var.legacy_project_id
  region     = var.region
  name       = "dembrane-prod-uploads"
  tags       = local.bucket_tags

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
