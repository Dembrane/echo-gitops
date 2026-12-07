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
