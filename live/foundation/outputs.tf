output "oidc_provider_arn" {
  description = "ARN of the GitHub Actions OIDC provider used by the CI roles."
  value       = module.iam_oidc.oidc_provider_arn
}

output "plan_role_arn" {
  description = "ARN of the read-only Terraform plan role for GitHub Actions."
  value       = module.iam_oidc.plan_role_arn
}

output "plan_role_name" {
  description = "Name of the read-only Terraform plan role."
  value       = module.iam_oidc.plan_role_name
}

output "apply_role_arn" {
  description = "ARN of the branch-restricted Terraform apply role."
  value       = module.iam_oidc.apply_role_arn
}

output "apply_role_name" {
  description = "Name of the branch-restricted Terraform apply role."
  value       = module.iam_oidc.apply_role_name
}

output "trusted_subjects" {
  description = "Which GitHub workflows may use the plan and the apply role. Check that they name your own repository."
  value       = module.iam_oidc.trusted_subjects
}

output "permissions_boundary_arn" {
  description = "ARN of the permissions boundary attached to both OIDC roles."
  value       = module.iam_oidc.permissions_boundary_arn
}

output "budget_name" {
  description = "Name of the monthly AWS Cost budget."
  value       = module.budgets.budget_name
}

output "budget_arn" {
  description = "ARN of the monthly AWS Cost budget."
  value       = module.budgets.budget_arn
}
