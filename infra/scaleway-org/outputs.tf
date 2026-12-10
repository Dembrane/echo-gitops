output "prod_project_id" {
  description = "TF_VAR_project_id for infra/scaleway-prod."
  value       = scaleway_account_project.prod.id
}

output "staging_project_id" {
  value = scaleway_account_project.staging.id
}

output "ops_project_id" {
  description = "TF_VAR_project_id for infra/scaleway-ops."
  value       = scaleway_account_project.ops.id
}

output "prod_operator_application_id" {
  value = scaleway_iam_application.prod_operator.id
}

output "ops_operator_application_id" {
  value = scaleway_iam_application.ops_operator.id
}
