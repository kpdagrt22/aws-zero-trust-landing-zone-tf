variable "github_org" {
  description = "GitHub organization or user that owns the repository allowed to assume the OIDC roles."
  type        = string

  validation {
    condition     = can(regex("^[A-Za-z0-9](?:[A-Za-z0-9-]{0,37}[A-Za-z0-9])?$", var.github_org))
    error_message = "github_org must be a valid GitHub organization or username."
  }
}

variable "github_repo" {
  description = "GitHub repository name allowed to assume the OIDC roles."
  type        = string

  validation {
    condition     = can(regex("^[A-Za-z0-9._-]{1,100}$", var.github_repo))
    error_message = "github_repo must be 1-100 characters of letters, digits, periods, underscores, or hyphens."
  }
}

variable "github_owner_id" {
  description = "Immutable GitHub owner ID used in OIDC sub claims for repositories created after July 15, 2026. Set together with github_repository_id; leave both null for legacy name-based subjects."
  type        = string
  default     = null

  validation {
    condition     = var.github_owner_id == null || can(regex("^[0-9]+$", var.github_owner_id))
    error_message = "github_owner_id must be null or a numeric GitHub owner ID."
  }
}

variable "github_repository_id" {
  description = "Immutable GitHub repository ID used in OIDC sub claims for repositories created after July 15, 2026. Set together with github_owner_id; leave both null for legacy name-based subjects."
  type        = string
  default     = null

  validation {
    condition = (var.github_owner_id == null) == (var.github_repository_id == null) && (
      var.github_repository_id == null || can(regex("^[0-9]+$", var.github_repository_id))
    )
    error_message = "github_owner_id and github_repository_id must both be null or both be set to numeric GitHub IDs."
  }
}

variable "allowed_apply_branch" {
  description = "Git branch whose GitHub Actions runs may assume the apply role. Compared with StringEquals, never wildcards."
  type        = string
  default     = "main"

  validation {
    condition     = can(regex("^[A-Za-z0-9._/-]+$", var.allowed_apply_branch)) && !strcontains(var.allowed_apply_branch, "..")
    error_message = "allowed_apply_branch must contain only letters, digits, '.', '_', '/', or '-' and must not contain '..'."
  }
}

variable "create_oidc_provider" {
  description = "Create the GitHub Actions OIDC provider. Set to false to reuse existing_oidc_provider_arn instead."
  type        = bool
  default     = true
}

variable "existing_oidc_provider_arn" {
  description = "ARN of an existing GitHub Actions OIDC provider. Required when create_oidc_provider is false."
  type        = string
  default     = null

  validation {
    condition = var.create_oidc_provider || (
      var.existing_oidc_provider_arn != null &&
      can(regex("^arn:aws[a-zA-Z-]*:iam::[0-9]{12}:oidc-provider/token.actions.githubusercontent.com$", var.existing_oidc_provider_arn))
    )
    error_message = "existing_oidc_provider_arn must be the ARN of the existing token.actions.githubusercontent.com OIDC provider when create_oidc_provider is false."
  }
}

variable "state_access_policy_arn" {
  description = "Optional ARN of the bootstrap policy that may read and write the remote state. Attached to the apply role only."
  type        = string
  default     = null

  validation {
    condition     = var.state_access_policy_arn == null || can(regex("^arn:aws[a-zA-Z-]*:iam::[0-9]{12}:policy/.+$", var.state_access_policy_arn))
    error_message = "state_access_policy_arn must be null or a valid IAM customer-managed policy ARN."
  }
}

variable "state_plan_policy_arn" {
  description = "Optional ARN of the bootstrap policy that may read the remote state and take the lock. Attached to the plan role."
  type        = string
  default     = null

  validation {
    condition     = var.state_plan_policy_arn == null || can(regex("^arn:aws[a-zA-Z-]*:iam::[0-9]{12}:policy/.+$", var.state_plan_policy_arn))
    error_message = "state_plan_policy_arn must be null or a valid IAM customer-managed policy ARN."
  }

  validation {
    condition     = var.state_plan_policy_arn == null || var.state_plan_policy_arn != var.state_access_policy_arn
    error_message = "state_plan_policy_arn must not be the policy of the apply role, which may write the state."
  }
}

variable "max_session_duration" {
  description = "Maximum session duration in seconds for both OIDC roles."
  type        = number
  default     = 3600

  validation {
    condition     = var.max_session_duration >= 3600 && var.max_session_duration <= 43200
    error_message = "max_session_duration must be between 3600 and 43200 seconds."
  }
}

variable "create_permissions_boundary" {
  description = "Limit both roles to what this landing zone needs. Set to false for your own Terraform, and set permissions_boundary_arn instead."
  type        = bool
  default     = true
}

variable "permissions_boundary_arn" {
  description = "ARN of the policy that limits both roles, whatever other policies they get. Required when create_permissions_boundary is false."
  type        = string
  default     = null

  validation {
    condition     = var.create_permissions_boundary == (var.permissions_boundary_arn == null)
    error_message = "Set permissions_boundary_arn when create_permissions_boundary is false, and only then."
  }

  validation {
    condition     = var.permissions_boundary_arn == null || can(regex("^arn:aws[a-zA-Z-]*:iam::([0-9]{12}|aws):policy/.+$", var.permissions_boundary_arn))
    error_message = "permissions_boundary_arn must be null or the ARN of an IAM policy."
  }
}

variable "name_prefix" {
  description = "The limit lets both roles manage buckets, keys, trails, log groups and topics whose names start with this. Use the same prefix in the other modules. The name of the bucket with the Terraform state must start with it too."
  type        = string
  default     = "aws-zero-trust"

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]{0,12}[a-z0-9]$", var.name_prefix))
    error_message = "name_prefix must be 2-14 lowercase letters, digits, or hyphens, and begin and end with a letter or digit."
  }
}

variable "permissions_boundary_name" {
  description = "Name of the policy that limits both roles, if this module creates it."
  type        = string
  default     = "github-actions-tf-permissions-boundary"

  validation {
    condition     = can(regex("^[A-Za-z0-9+=,.@_-]{1,128}$", var.permissions_boundary_name))
    error_message = "permissions_boundary_name must be 1-128 characters using letters, digits, or +=,.@_-."
  }
}

variable "plan_role_name" {
  description = "Name of the read-only Terraform plan role assumed by GitHub Actions pull requests."
  type        = string
  default     = "github-actions-tf-plan"

  validation {
    condition     = can(regex("^[A-Za-z0-9+=,.@_-]{1,64}$", var.plan_role_name))
    error_message = "plan_role_name must be 1-64 characters using letters, digits, or +=,.@_-."
  }
}

variable "apply_role_name" {
  description = "Name of the Terraform apply role assumed only from the allowed GitHub branch."
  type        = string
  default     = "github-actions-tf-apply"

  validation {
    condition     = can(regex("^[A-Za-z0-9+=,.@_-]{1,64}$", var.apply_role_name))
    error_message = "apply_role_name must be 1-64 characters using letters, digits, or +=,.@_-."
  }
}

variable "tags" {
  description = "Additional tags applied to module resources."
  type        = map(string)
  default     = {}
}
