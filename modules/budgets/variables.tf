variable "budget_name" {
  description = "Name of the monthly AWS Cost budget."
  type        = string
  default     = "aws-zero-trust-monthly-cost"

  validation {
    condition     = can(regex("^[A-Za-z0-9._-]{1,100}$", var.budget_name))
    error_message = "budget_name must be 1-100 characters using letters, digits, periods, underscores, or hyphens."
  }
}

variable "monthly_limit_usd" {
  description = "Monthly cost budget limit in USD."
  type        = number
  default     = 50

  validation {
    condition     = var.monthly_limit_usd > 0
    error_message = "monthly_limit_usd must be greater than 0."
  }
}

variable "alert_email_addresses" {
  description = "Non-empty list of email addresses that receive budget notifications. Each address must confirm the AWS Budgets subscription email."
  type        = list(string)

  validation {
    condition = length(var.alert_email_addresses) > 0 && alltrue([
      for email in var.alert_email_addresses : can(regex("^[^@\\s]+@[^@\\s]+\\.[^@\\s]+$", email))
    ])
    error_message = "alert_email_addresses must contain at least one valid email address."
  }
}

variable "tags" {
  description = "Additional tags applied to the budget."
  type        = map(string)
  default     = {}
}
