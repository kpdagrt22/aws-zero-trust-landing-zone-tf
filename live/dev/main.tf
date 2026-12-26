module "kms" {
  source = "../../modules/kms"

  environment             = var.environment
  deletion_window_in_days = var.kms_deletion_window_in_days
}

module "vpc" {
  source = "../../modules/vpc"

  environment                = var.environment
  availability_zone_names    = var.availability_zone_names
  vpc_cidr                   = var.vpc_cidr
  kms_key_arn                = module.kms.key_arn
  enable_interface_endpoints = var.enable_interface_endpoints
  flow_log_retention_days    = var.flow_log_retention_days
}

module "security_baseline" {
  source = "../../modules/security-baseline"

  count = var.enable_security_baseline ? 1 : 0

  environment               = var.environment
  kms_key_arn               = module.kms.key_arn
  force_destroy_log_buckets = true
}

# They need a trail of CloudTrail, such as the one of the security baseline.
module "account_alerts" {
  source = "../../modules/account-alerts"

  count = length(var.alert_email_addresses) > 0 ? 1 : 0

  email_addresses = var.alert_email_addresses
}
