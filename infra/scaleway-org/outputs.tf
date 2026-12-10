output "prod_project_id" {
  description = "TF_VAR_project_id for infra/scaleway-prod."
  value       = scaleway_account_project.prod.id
}

output "staging_project_id" {
  value = scaleway_account_project.staging.id
}

output "prod_operator_application_id" {
  value = scaleway_iam_application.prod_operator.id
}
