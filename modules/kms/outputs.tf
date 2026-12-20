output "key_id" {
  description = "ID of the platform KMS customer-managed key."
  value       = aws_kms_key.platform.key_id
}

output "key_arn" {
  description = "ARN of the platform KMS customer-managed key."
  value       = aws_kms_key.platform.arn
}

output "alias_arn" {
  description = "ARN of the platform KMS alias."
  value       = aws_kms_alias.platform.arn
}

output "alias_name" {
  description = "Name of the platform KMS alias."
  value       = aws_kms_alias.platform.name
}
