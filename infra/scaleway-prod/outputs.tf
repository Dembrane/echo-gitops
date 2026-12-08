output "ingress_ip" {
  value = scaleway_lb_ip.ingress.ip_address
}

output "cluster_id" {
  value = scaleway_k8s_cluster.main.id
}

output "uploads_bucket" {
  value = scaleway_object_bucket.uploads.name
}

output "uploads_endpoint" {
  value = scaleway_object_bucket.uploads.api_endpoint
}

output "registry_endpoint" {
  value = scaleway_registry_namespace.main.endpoint
}

output "database_instance_id" {
  description = "RDB instance id, for the CA certificate (scw rdb instance get-certificate)."
  value       = scaleway_rdb_instance.main.id
}

output "copyhost_public_ip" {
  description = "Goes into the source database's trusted sources for the length of the copy."
  value       = try(scaleway_instance_ip.copyhost[0].address, null)
}

output "sam_obs_database_name" {
  description = "PostgreSQL database name for sam observability on the production RDB instance."
  value       = scaleway_rdb_database.sam_obs.name
}
