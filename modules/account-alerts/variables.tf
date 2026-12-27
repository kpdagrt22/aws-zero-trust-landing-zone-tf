variable "email_addresses" {
  description = "Who gets the alerts. Each address first gets an email from AWS with a link to confirm."
  type        = set(string)

  validation {
    condition     = alltrue([for address in var.email_addresses : can(regex("^[^@\\s]+@[^@\\s]+$", address))])
    error_message = "email_addresses must be email addresses."
  }
}

variable "name" {
  description = "Name of the topic and the role, and the start of the names of all rules."
  type        = string
  default     = "account-alerts"

  validation {
    condition     = can(regex("^[a-zA-Z0-9][a-zA-Z0-9-]{2,39}$", var.name))
    error_message = "name must have 3 to 40 letters, digits or hyphens."
  }
}

variable "expected_role_arns" {
  description = "Roles that change access, keys and buckets as their job, for example the one that runs Terraform. Such changes by them send no alert, everything else still does."
  type        = set(string)
  default     = []

  validation {
    condition     = alltrue([for arn in var.expected_role_arns : can(regex("^arn:[a-z-]+:iam::[0-9]{12}:role/[^*?]+$", arn))])
    error_message = "expected_role_arns must be the full ARNs of roles, such as arn:aws:iam::111122223333:role/deploy, without wildcards."
  }
}

variable "other_regions" {
  description = "Regions to watch besides the one of the provider. AWS reports all changes to IAM in us-east-1, and sign-ins of the root user in one of these three."
  type        = set(string)
  default     = ["us-east-1", "us-east-2", "us-west-2"]
}

variable "kms_key_arn" {
  description = "Your own KMS key to encrypt the messages while SNS stores them. Its key policy must let IAM policies of the account decide, as the one of the module kms does. If somebody disables this key, no alerts arrive, not even about that. Null stores them without a key."
  type        = string
  default     = null
}

variable "tags" {
  description = "Tags for all resources."
  type        = map(string)
  default     = {}
}
