output "audit_bucket_name" {
  description = "Name of the hardened S3 bucket shared by CloudTrail and AWS Config."
  value       = aws_s3_bucket.audit.bucket
}

output "audit_bucket_arn" {
  description = "ARN of the hardened S3 bucket shared by CloudTrail and AWS Config."
  value       = aws_s3_bucket.audit.arn
}

output "cloudtrail_arn" {
  description = "ARN of the multi-region CloudTrail trail, or null when CloudTrail is disabled."
  value       = one(aws_cloudtrail.main[*].arn)
}

output "guardduty_detector_id" {
  description = "ID of the GuardDuty detector, or null when GuardDuty is disabled."
  value       = one(aws_guardduty_detector.main[*].id)
}

output "config_recorder_name" {
  description = "Name of the AWS Config configuration recorder, or null when AWS Config is disabled."
  value       = one(aws_config_configuration_recorder.main[*].name)
}

output "security_hub_arn" {
  description = "ARN of the Security Hub account resource, or null when Security Hub is disabled."
  value       = one(aws_securityhub_account.main[*].arn)
}
