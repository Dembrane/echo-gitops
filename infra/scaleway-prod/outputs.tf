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

output "dns_records_at_switch" {
  description = "What the switch night creates or moves, whether or not DNS is on."
  value       = { for k, r in local.dns_records : k => r.content }
}
