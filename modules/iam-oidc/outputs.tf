output "oidc_provider_arn" {
  description = "ARN of the GitHub Actions OIDC provider used by the roles."
  value       = local.oidc_provider_arn
}

output "plan_role_arn" {
  description = "ARN of the read-only Terraform plan role."
  value       = aws_iam_role.plan.arn
}

output "plan_role_name" {
  description = "Name of the read-only Terraform plan role."
  value       = aws_iam_role.plan.name
}

output "apply_role_arn" {
  description = "ARN of the Terraform apply role restricted to the allowed branch."
  value       = aws_iam_role.apply.arn
}

output "apply_role_name" {
  description = "Name of the Terraform apply role restricted to the allowed branch."
  value       = aws_iam_role.apply.name
}

output "trusted_subjects" {
  description = "Which GitHub workflows may use the plan and the apply role. Check that they name your own repository."
  value = {
    plan  = local.plan_subject
    apply = local.apply_subject
  }
}

output "permissions_boundary_arn" {
  description = "ARN of the permissions boundary attached to both OIDC roles."
  value       = aws_iam_policy.cicd_permissions_boundary.arn
}
