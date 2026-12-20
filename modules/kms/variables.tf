variable "environment" {
  description = "Environment label used in the KMS alias name (alias/aws-zero-trust-<environment>-platform)."
  type        = string
  default     = "dev"

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]{0,18}[a-z0-9]$", var.environment))
    error_message = "environment must be 2-20 lowercase letters, digits, or hyphens, and begin and end with a letter or digit."
  }
}

variable "deletion_window_in_days" {
  description = "Waiting period in days before a scheduled KMS key deletion completes. Lab-friendly minimum is 7 days."
  type        = number
  default     = 7

  validation {
    condition     = var.deletion_window_in_days >= 7 && var.deletion_window_in_days <= 30
    error_message = "deletion_window_in_days must be between 7 and 30."
  }
}

variable "tags" {
  description = "Additional tags applied to KMS resources."
  type        = map(string)
  default     = {}
}
