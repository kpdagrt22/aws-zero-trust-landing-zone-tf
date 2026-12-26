variable "aws_region" {
  description = "AWS Region for the persistent foundation control plane."
  type        = string
  default     = "ap-south-1"

  validation {
    condition     = can(regex("^[a-z]{2}(-[a-z]+)+-[0-9]$", var.aws_region))
    error_message = "aws_region must be a valid AWS Region code, such as ap-south-1."
  }
}

variable "alert_email_addresses" {
  description = "Non-empty list of email addresses that receive budget notifications."
  type        = list(string)
}

variable "monthly_limit_usd" {
  description = "Monthly cost budget limit in USD."
  type        = number
  default     = 50
}

variable "state_access_policy_arn" {
  description = "Optional ARN of the bootstrap policy that may read and write the remote state, for the apply role."
  type        = string
  default     = null
}

variable "state_plan_policy_arn" {
  description = "Optional ARN of the bootstrap policy that may read the remote state and take the lock, for the plan role."
  type        = string
  default     = null
}

variable "github_org" {
  description = "GitHub organization or user that owns the repository whose workflows may use the CI roles."
  type        = string
}

variable "github_repo" {
  description = "GitHub repository whose workflows may use the CI roles."
  type        = string
}

variable "github_owner_id" {
  description = "Immutable GitHub owner ID for OIDC sub claims (repositories created after July 15, 2026). Set together with github_repository_id."
  type        = string
  default     = null
}

variable "github_repository_id" {
  description = "Immutable GitHub repository ID for OIDC sub claims (repositories created after July 15, 2026). Set together with github_owner_id."
  type        = string
  default     = null
}

variable "create_oidc_provider" {
  description = "Create the GitHub Actions OIDC provider. Set to false to reuse existing_oidc_provider_arn."
  type        = bool
  default     = true
}

variable "existing_oidc_provider_arn" {
  description = "Existing GitHub Actions OIDC provider ARN when create_oidc_provider is false."
  type        = string
  default     = null
}
