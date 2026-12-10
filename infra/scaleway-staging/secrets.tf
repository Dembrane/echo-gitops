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
    INGRESS_IP_ID=${scaleway_lb_ip.ingress.id}
    CLUSTER_ID=${scaleway_k8s_cluster.main.id}
    PRIVATE_NETWORK_ID=${scaleway_vpc_private_network.main.id}
    DB_INSTANCE_ID=${scaleway_rdb_instance.main.id}
    REGISTRY_ENDPOINT=${scaleway_registry_namespace.main.endpoint}
    UPLOADS_BUCKET=${scaleway_object_bucket.uploads.name}
    UPLOADS_ENDPOINT=https://s3.${var.region}.scw.cloud
  EOT
}

locals {
  db_host = scaleway_rdb_instance.main.private_network[0].ip
  db_port = scaleway_rdb_instance.main.private_network[0].port
}

resource "local_sensitive_file" "database" {
  filename        = "${local.secrets_dir}/database.env"
  file_permission = "0600"
  content         = <<-EOT
    POSTGRES_HOST=${local.db_host}
    POSTGRES_PORT=${local.db_port}
    POSTGRES_DB=${scaleway_rdb_database.app.name}
    POSTGRES_USER=${scaleway_rdb_instance.main.user_name}
    POSTGRES_PASSWORD=${random_password.db.result}
    APP_DB_USER=${scaleway_rdb_user.app.name}
    APP_DB_PASSWORD=${random_password.db_app.result}
    DATABASE_URL=postgresql://${scaleway_rdb_instance.main.user_name}:${random_password.db.result}@${local.db_host}:${local.db_port}/${scaleway_rdb_database.app.name}?sslmode=require
    APP_DATABASE_URL=postgresql://${scaleway_rdb_user.app.name}:${random_password.db_app.result}@${local.db_host}:${local.db_port}/${scaleway_rdb_database.app.name}?sslmode=require
  EOT
}
