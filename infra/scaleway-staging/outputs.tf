output "cluster_id" {
  value = scaleway_k8s_cluster.main.id
}

output "ingress_ip" {
  description = "dashboard, portal and api.staging.dembrane.com point here."
  value       = scaleway_lb_ip.ingress.ip_address
}

output "registry_endpoint" {
  value = scaleway_registry_namespace.main.endpoint
}
