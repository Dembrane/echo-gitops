output "ops_project_id" {
  description = "TF_VAR_project_id for infra/scaleway-ops."
  value       = scaleway_account_project.ops.id
}

output "staging_project_id" {
  description = "TF_VAR_project_id for infra/scaleway-staging."
  value       = var.staging_project_id
}
