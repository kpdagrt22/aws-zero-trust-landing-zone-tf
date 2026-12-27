variable "bucket_name" {
  description = "Name of the bucket. It must be unique in all of AWS, so include the account number or a random part."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]{1,55}[a-z0-9]$", var.bucket_name))
    error_message = "bucket_name must have 3 to 57 lowercase letters, digits or hyphens, because the names of the roles start with it."
  }
}

variable "retention_days" {
  description = "For how many days nobody can delete a record. It counts from the day the record was added."
  type        = number
  default     = 365

  validation {
    condition     = var.retention_days >= 1 && var.retention_days <= 36500 && floor(var.retention_days) == var.retention_days
    error_message = "retention_days must be a whole number between 1 and 36500."
  }
}

variable "lock_mode" {
  description = "GOVERNANCE: somebody with a special permission can still delete records. COMPLIANCE: nobody can, not even the root user or AWS."
  type        = string
  default     = "GOVERNANCE"

  validation {
    condition     = contains(["GOVERNANCE", "COMPLIANCE"], var.lock_mode)
    error_message = "lock_mode must be GOVERNANCE or COMPLIANCE."
  }
}

variable "delete_after_days" {
  description = "Delete records after this many days. Must be more than retention_days. Null keeps them forever."
  type        = number
  default     = null

  validation {
    condition     = var.delete_after_days == null ? true : var.delete_after_days > var.retention_days
    error_message = "delete_after_days must be more than retention_days, because locked records cannot be deleted."
  }
}

variable "kms_key_arn" {
  description = "Your own KMS key for the encryption. Its key policy must let IAM policies of the account decide, as the one of the module kms does. Null uses a key of S3, which costs nothing."
  type        = string
  default     = null
}

variable "writer_trust_policy" {
  description = "Trust policy (JSON) that says who may use the role that adds records."
  type        = string

  validation {
    condition     = can(jsondecode(var.writer_trust_policy).Statement)
    error_message = "writer_trust_policy must be a policy in JSON."
  }
}

variable "reader_trust_policy" {
  description = "Trust policy (JSON) that says who may use the role that reads records, for example your auditors."
  type        = string

  validation {
    condition     = can(jsondecode(var.reader_trust_policy).Statement)
    error_message = "reader_trust_policy must be a policy in JSON."
  }
}

variable "tags" {
  description = "Tags for all resources."
  type        = map(string)
  default     = {}
}
