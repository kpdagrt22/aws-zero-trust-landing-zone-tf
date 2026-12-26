module "iam_oidc" {
  source = "../../modules/iam-oidc"

  github_org                 = var.github_org
  github_repo                = var.github_repo
  github_owner_id            = var.github_owner_id
  github_repository_id       = var.github_repository_id
  create_oidc_provider       = var.create_oidc_provider
  existing_oidc_provider_arn = var.existing_oidc_provider_arn
  state_access_policy_arn    = var.state_access_policy_arn
  state_plan_policy_arn      = var.state_plan_policy_arn
}

module "budgets" {
  source = "../../modules/budgets"

  monthly_limit_usd     = var.monthly_limit_usd
  alert_email_addresses = var.alert_email_addresses
}
