variable "aws_region" {
  description = "AWS Region for the ephemeral dev lab."
  type        = string
  default     = "ap-south-1"

  validation {
    condition     = can(regex("^[a-z]{2}(-[a-z]+)+-[0-9]$", var.aws_region))
    error_message = "aws_region must be a valid AWS Region code, such as ap-south-1."
  }
}

variable "environment" {
  description = "Environment label used in KMS alias and VPC resource names."
  type        = string
  default     = "dev"
}

variable "availability_zone_names" {
  description = "Exactly two Availability Zone names in aws_region used for the public and private subnets."
  type        = list(string)
  default     = ["ap-south-1a", "ap-south-1b"]
}

variable "vpc_cidr" {
  description = "IPv4 CIDR block for the dev VPC."
  type        = string
  default     = "10.20.0.0/16"
}

variable "kms_deletion_window_in_days" {
  description = "KMS pending-deletion window in days for the ephemeral lab key."
  type        = number
  default     = 7
}

variable "enable_interface_endpoints" {
  description = "Create STS, ECR API, and ECR Docker Interface endpoints in both private subnets."
  type        = bool
  default     = true
}

variable "flow_log_retention_days" {
  description = "CloudWatch Logs retention in days for VPC Flow Logs."
  type        = number
  default     = 7
}

variable "enable_security_baseline" {
  description = "Enable CloudTrail, GuardDuty, AWS Config, Security Hub, and the shared audit bucket in the ephemeral dev stack."
  type        = bool
  default     = true
}

variable "alert_email_addresses" {
  description = "Who gets an email about dangerous changes in the account. An empty list creates no alerts."
  type        = list(string)
  default     = []
}
