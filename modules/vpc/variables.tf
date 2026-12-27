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
  description = "Environment label used in resource names."
  type        = string
  default     = "dev"

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]{0,18}[a-z0-9]$", var.environment))
    error_message = "environment must be 2-20 lowercase letters, digits, or hyphens, and begin and end with a letter or digit."
  }
}

variable "availability_zone_names" {
  description = "Exactly two Availability Zone names in the configured Region used to pin deterministic AZ selection."
  type        = list(string)
  default     = ["ap-south-1a", "ap-south-1b"]

  validation {
    condition = length(var.availability_zone_names) == 2 && length(distinct(var.availability_zone_names)) == 2 && alltrue([
      for az in var.availability_zone_names : can(regex("^[a-z]{2}(-[a-z]+)+-[0-9][a-z]$", az))
    ])
    error_message = "availability_zone_names must contain exactly two distinct Availability Zone names for the provider Region (for example, ap-south-1a and ap-south-1b)."
  }
}

variable "vpc_cidr" {
  description = "IPv4 CIDR block for the VPC. Must be /20 or larger so four subnets can be carved out."
  type        = string
  default     = "10.20.0.0/16"

  validation {
    condition     = can(cidrhost(var.vpc_cidr, 0)) && try(tonumber(split("/", var.vpc_cidr)[1]), 99) <= 20
    error_message = "vpc_cidr must be a valid IPv4 CIDR block with a prefix length of /20 or larger (for example, 10.20.0.0/16)."
  }
}

variable "enable_interface_endpoints" {
  description = "Create Interface VPC endpoints for STS, ECR API, and ECR Docker in both private subnets. The S3 Gateway endpoint is always created."
  type        = bool
  default     = true
}

variable "kms_key_arn" {
  description = "ARN of the KMS key used to encrypt the VPC Flow Logs CloudWatch log group."
  type        = string

  validation {
    condition     = can(regex("^arn:aws[a-zA-Z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/.+$", var.kms_key_arn))
    error_message = "kms_key_arn must be a valid KMS key ARN."
  }
}

variable "flow_log_retention_days" {
  description = "Retention in days for the VPC Flow Logs CloudWatch log group. Defaults to 7 days to keep the ephemeral lab inexpensive."
  type        = number
  default     = 7

  validation {
    condition = contains([
      1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653,
    ], var.flow_log_retention_days)
    error_message = "flow_log_retention_days must be a retention period supported by CloudWatch Logs (for example, 7, 14, 30, 90, or 365)."
  }
}

variable "tags" {
  description = "Additional tags applied to VPC resources."
  type        = map(string)
  default     = {}
}
