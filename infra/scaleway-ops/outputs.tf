output "cluster_id" {
  description = "Kapsule cluster ID for dembrane-ops."
  value       = scaleway_k8s_cluster.main.id
}

output "ingress_ip" {
  description = "Reserved public IP for the ops ingress load balancer (argocd, grafana, prometheus-ingest)."
  value       = scaleway_lb_ip.ingress.ip_address
}

output "private_network_id" {
  description = "Scaleway Private Network ID for dembrane-ops."
  value       = scaleway_vpc_private_network.main.id
}
