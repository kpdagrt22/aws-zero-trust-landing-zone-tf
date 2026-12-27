variable "aws_region" {
  description = "AWS Region for the Terraform state bucket."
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
  description = "Only to move a setup from before v0.2.0: the name of its DynamoDB table, which was aws-zero-trust-tf-locks. Null removes the table."
  type        = string
  default     = null

  validation {
    condition     = var.lock_table_name == null || can(regex("^[A-Za-z0-9_.-]{3,255}$", var.lock_table_name))
    error_message = "lock_table_name must be 3-255 characters and contain only letters, digits, underscores, hyphens, or periods."
  }
}

variable "allowed_role_names" {
  description = "Optional IAM role names that may read and write the Terraform state. IAM users are intentionally unsupported."
  type        = list(string)
  default     = []

  validation {
    condition = alltrue([
      for role_name in var.allowed_role_names : can(regex("^[A-Za-z0-9+=,.@_-]{1,64}$", role_name))
    ])
    error_message = "Each allowed_role_names entry must be a valid IAM role name of 1-64 characters using letters, digits, or +=,.@_-."
  }
}
