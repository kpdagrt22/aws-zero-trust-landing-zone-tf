variable "name_prefix" {
  description = "Start of the names of all resources, for example the name of your company or project. If CI manages them with the roles of iam-oidc, use the same prefix there."
  type        = string
  default     = "aws-zero-trust"

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]{0,12}[a-z0-9]$", var.name_prefix))
    error_message = "name_prefix must be 2-14 lowercase letters, digits, or hyphens, and begin and end with a letter or digit."
  }
}

variable "environment" {
  description = "Environment label used in resource and audit bucket names (2-12 lowercase characters so <name_prefix>-audit-<environment>-<account>-<region> stays within S3's 63-character limit)."
  type        = string
  default     = "dev"

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]{0,10}[a-z0-9]$", var.environment))
    error_message = "environment must be 2-12 lowercase letters, digits, or hyphens, and begin and end with a letter or digit."
  }
}

variable "kms_key_arn" {
  description = "ARN of the KMS customer-managed key used for CloudTrail, CloudWatch Logs, and the audit S3 bucket."
  type        = string

  validation {
    condition     = can(regex("^arn:aws[a-zA-Z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/.+$", var.kms_key_arn))
    error_message = "kms_key_arn must be a valid KMS key ARN."
  }
}

variable "force_destroy_log_buckets" {
  description = "Allow Terraform to delete the audit S3 bucket even when it contains CloudTrail/Config log objects. Keep false for persistent stacks; set true only for ephemeral lab teardown."
  type        = bool
  default     = false
}

variable "enable_cloudtrail" {
  description = "Create the multi-region CloudTrail trail with log-file validation, KMS encryption, and CloudWatch Logs delivery."
  type        = bool
  default     = true
}

variable "enable_guardduty" {
  description = "Enable the GuardDuty detector."
  type        = bool
  default     = true
}

variable "enable_config" {
  description = "Enable AWS Config recorder, delivery channel, recorder status, and dedicated IAM role."
  type        = bool
  default     = true
}

variable "enable_security_hub" {
  description = "Enable Security Hub and subscribe to CIS AWS Foundations Benchmark v3.0.0 and AWS Foundational Security Best Practices v1.0.0."
  type        = bool
  default     = true
}

variable "log_retention_days" {
  description = "CloudWatch Logs retention in days for CloudTrail logs. S3 noncurrent versions expire after 90 days."
  type        = number
  default     = 7

  validation {
    condition = contains([
      1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653,
    ], var.log_retention_days)
    error_message = "log_retention_days must be a retention period supported by CloudWatch Logs (for example, 7, 14, 30, 90, or 365)."
  }
}

variable "tags" {
  description = "Additional tags applied to security-baseline resources."
  type        = map(string)
  default     = {}
}
