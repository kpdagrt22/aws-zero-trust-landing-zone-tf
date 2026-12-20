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
