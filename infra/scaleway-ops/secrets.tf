# Kubeconfig and cluster metadata go to files outside the repo, mode 600. They are also in
# the private remote state bucket (dembrane-ops-tfstate).

locals {
  secrets_dir = pathexpand(var.secrets_dir)
}

resource "local_sensitive_file" "kubeconfig" {
  filename        = pathexpand(var.kubeconfig_path)
  content         = scaleway_k8s_cluster.main.kubeconfig[0].config_file
  file_permission = "0600"
}

resource "local_sensitive_file" "infra" {
  filename        = "${local.secrets_dir}/infra.env"
  file_permission = "0600"
  content         = <<-EOT
    INGRESS_IP=${scaleway_lb_ip.ingress.ip_address}
    CLUSTER_ID=${scaleway_k8s_cluster.main.id}
    PRIVATE_NETWORK_ID=${scaleway_vpc_private_network.main.id}
  EOT
}
