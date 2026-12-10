# Staging on Scaleway: production's shape at the smallest sizes. Its own project, state, network,
# cluster, database, bucket and registry namespace; nothing here is shared with production.
# Keys for the app, CI and image pulls are made in infra/scaleway-operators.

locals {
  tags = ["env=staging", "app=dembrane", "managed-by=terraform", "region=${var.region}"]
  bucket_tags = {
    env          = "staging"
    app          = "dembrane"
    "managed-by" = "terraform"
    region       = var.region
  }
  secrets_dir = pathexpand(var.secrets_dir)
}

# ---- network ----------------------------------------------------------------

resource "scaleway_vpc" "main" {
  region = var.region
  name   = "dembrane-staging"
  tags   = local.tags
}

resource "scaleway_vpc_private_network" "main" {
  region = var.region
  name   = "dembrane-staging"
  vpc_id = scaleway_vpc.main.id
  tags   = local.tags
}

# ---- kubernetes -------------------------------------------------------------

resource "scaleway_k8s_cluster" "main" {
  region                      = var.region
  name                        = "dembrane-staging"
  type                        = "kapsule"
  version                     = var.k8s_version
  cni                         = "cilium"
  private_network_id          = scaleway_vpc_private_network.main.id
  delete_additional_resources = true # staging's load balancer and volumes go with the cluster
  tags                        = local.tags

  auto_upgrade {
    enable                        = true
    maintenance_window_start_hour = 3
    maintenance_window_day        = "tuesday" # before production's Sunday window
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

# The ingress load balancer's address; dashboard, portal and api.staging.dembrane.com point here.
resource "scaleway_lb_ip" "ingress" {
  zone = var.zone
  tags = local.tags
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
  name                      = "dembrane-staging"
  engine                    = "PostgreSQL-16"
  node_type                 = var.db_node_type
  is_ha_cluster             = false # production runs a standby; staging does not need one
  user_name                 = "dembrane_admin"
  password                  = random_password.db.result
  volume_type               = "sbs_5k"
  volume_size_in_gb         = var.db_volume_gb
  disable_backup            = false
  backup_schedule_retention = 7
  encryption_at_rest        = true # as production; only settable at creation
  tags                      = local.tags

  private_network {
    pn_id       = scaleway_vpc_private_network.main.id
    enable_ipam = true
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

# The runtime login, as in production: the migrate job runs as dembrane_admin and grants this
# role its data rights, so the app cannot change the schema.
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
  lifecycle {
    ignore_changes = [permission]
  }
  region        = var.region
  instance_id   = scaleway_rdb_instance.main.id
  user_name     = scaleway_rdb_user.app.name
  database_name = scaleway_rdb_database.app.name
  permission    = "readwrite"
}

# No public endpoint: the app and the seed load (a pod in the cluster) reach the database over
# the private network.
resource "scaleway_rdb_acl" "main" {
  region      = var.region
  instance_id = scaleway_rdb_instance.main.id
  acl_rules {
    ip          = "192.0.2.1/32"
    description = "placeholder: public access closed"
  }
}

# ---- object storage -----------------------------------------------------------

resource "scaleway_object_bucket" "uploads" {
  region = var.region
  name   = "dembrane-staging-uploads"
  tags   = local.bucket_tags

  cors_rule {
    allowed_origins = var.cors_origins
    allowed_methods = ["GET", "PUT", "POST", "HEAD", "DELETE"]
    allowed_headers = ["*"]
    expose_headers  = ["ETag"]
    max_age_seconds = 3600
  }
}

# ---- registry -----------------------------------------------------------------

# Every main commit's images, tagged by commit hash; a release adds its version tag to the same
# image. CI prunes to the newest 20 commits and 5 versions (Dembrane/echo
# .github/workflows/registry-retention.yml). Production's namespace is separate.
resource "scaleway_registry_namespace" "main" {
  region      = var.region
  name        = "dembrane-staging"
  description = "Images of every main commit"
  is_public   = false
}
