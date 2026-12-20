output "vpc_id" {
  description = "ID of the dev VPC."
  value       = module.vpc.vpc_id
}

output "vpc_arn" {
  description = "ARN of the dev VPC."
  value       = module.vpc.vpc_arn
}

output "vpc_cidr_block" {
  description = "IPv4 CIDR block of the dev VPC."
  value       = module.vpc.vpc_cidr_block
}

output "public_subnet_ids" {
  description = "IDs of the public subnets."
  value       = module.vpc.public_subnet_ids
}

output "private_subnet_ids" {
  description = "IDs of the private subnets."
  value       = module.vpc.private_subnet_ids
}

output "s3_endpoint_id" {
  description = "ID of the S3 Gateway VPC endpoint."
  value       = module.vpc.s3_endpoint_id
}

output "interface_endpoint_ids" {
  description = "Map of interface service name to VPC endpoint ID."
  value       = module.vpc.interface_endpoint_ids
}

output "flow_log_group_arn" {
  description = "ARN of the KMS-encrypted VPC Flow Logs CloudWatch log group."
  value       = module.vpc.flow_log_group_arn
}

output "kms_key_id" {
  description = "ID of the platform KMS CMK."
  value       = module.kms.key_id
}

output "kms_key_arn" {
  description = "ARN of the platform KMS CMK."
  value       = module.kms.key_arn
}

output "kms_alias_name" {
  description = "Name of the platform KMS alias."
  value       = module.kms.alias_name
}

output "kms_alias_arn" {
  description = "ARN of the platform KMS alias."
  value       = module.kms.alias_arn
}

output "audit_bucket_name" {
  description = "Name of the hardened audit S3 bucket, or null when the security baseline is disabled."
  value       = one(module.security_baseline[*].audit_bucket_name)
}

output "audit_bucket_arn" {
  description = "ARN of the hardened audit S3 bucket, or null when the security baseline is disabled."
  value       = one(module.security_baseline[*].audit_bucket_arn)
}

output "cloudtrail_arn" {
  description = "ARN of the multi-region CloudTrail trail, or null when the security baseline is disabled."
  value       = one(module.security_baseline[*].cloudtrail_arn)
}

output "guardduty_detector_id" {
  description = "ID of the GuardDuty detector, or null when the security baseline is disabled."
  value       = one(module.security_baseline[*].guardduty_detector_id)
}

output "config_recorder_name" {
  description = "Name of the AWS Config configuration recorder, or null when the security baseline is disabled."
  value       = one(module.security_baseline[*].config_recorder_name)
}

output "security_hub_arn" {
  description = "ARN of the Security Hub account resource, or null when the security baseline is disabled."
  value       = one(module.security_baseline[*].security_hub_arn)
}
