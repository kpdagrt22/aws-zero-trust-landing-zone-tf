variable "aws_region" {
  description = "AWS Region for the Terraform state bucket, lock table, and bootstrap resources."
  type        = string
  default     = "ap-south-1"

  validation {
    condition     = can(regex("^[a-z]{2}(-[a-z]+)+-[0-9]$", var.aws_region))
    error_message = "aws_region must be a valid AWS Region code, such as ap-south-1."
  }
}

variable "state_bucket_prefix" {
  description = "Prefix for the S3 bucket that stores Terraform remote state. The AWS account ID and Region are appended for global uniqueness."
  type        = string
  default     = "aws-zero-trust-tfstate"

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]{1,30}[a-z0-9]$", var.state_bucket_prefix))
    error_message = "state_bucket_prefix must be 3-32 characters of lowercase letters, digits, or hyphens, and begin and end with a letter or digit."
  }
}

variable "lock_table_name" {
  description = "Name of the DynamoDB table used for Terraform state locking."
  type        = string
  default     = "aws-zero-trust-tf-locks"

  validation {
    condition     = can(regex("^[A-Za-z0-9_.-]{3,255}$", var.lock_table_name))
    error_message = "lock_table_name must be 3-255 characters and contain only letters, digits, underscores, hyphens, or periods."
  }
}

variable "allowed_role_names" {
  description = "Optional IAM role names to which the least-privilege Terraform state access policy is attached. IAM users are intentionally unsupported."
  type        = list(string)
  default     = []

  validation {
    condition = alltrue([
      for role_name in var.allowed_role_names : can(regex("^[A-Za-z0-9+=,.@_-]{1,64}$", role_name))
    ])
    error_message = "Each allowed_role_names entry must be a valid IAM role name of 1-64 characters using letters, digits, or +=,.@_-."
  }
}
