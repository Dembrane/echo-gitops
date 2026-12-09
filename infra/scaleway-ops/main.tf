# Operations cluster on Scaleway (nl-ams): its own project, its own state, and its own
# failure domain apart from production (infra/scaleway-prod) and staging. Runs hub Argo CD
# and central Grafana + Alertmanager so observability and deployment control stay up even
# if a workload cluster goes down.

locals {
  tags = ["env=ops", "app=dembrane", "managed-by=terraform", "region=${var.region}"]
}

# ---- network ----------------------------------------------------------------

resource "scaleway_vpc" "main" {
  region = var.region
  name   = "dembrane-ops"
  tags   = local.tags
}

resource "scaleway_vpc_private_network" "main" {
  region = var.region
  name   = "dembrane-ops"
  vpc_id = scaleway_vpc.main.id
  tags   = local.tags
}

# ---- kubernetes -------------------------------------------------------------

resource "scaleway_k8s_cluster" "main" {
  region                      = var.region
  name                        = "dembrane-ops"
  type                        = "kapsule"
  version                     = var.k8s_version
  cni                         = "cilium"
  private_network_id          = scaleway_vpc_private_network.main.id
  delete_additional_resources = false # a destroy must not take the load balancer or volumes with it
  tags                        = local.tags

  auto_upgrade {
    enable                        = var.auto_upgrade_enabled
    maintenance_window_start_hour = 3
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

# Fixed public address for the ops ingress load balancer (argocd.dembrane.com, grafana.dembrane.com,
# prometheus-ingest.dembrane.com).
resource "scaleway_lb_ip" "ingress" {
  zone = var.zone
  tags = local.tags

  lifecycle {
    prevent_destroy = true
  }
}
