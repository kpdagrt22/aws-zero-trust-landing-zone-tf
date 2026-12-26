# An archive for the audit trail of the MCP gateway
# (https://github.com/kpdagrt22/mcp-oauth21-security-gateway).

terraform {
  required_version = ">= 1.10.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.75"
    }
  }
}

variable "eks_cluster_name" {
  description = "The EKS cluster in which the job runs that copies the records."
  type        = string
}

variable "auditor_arns" {
  description = "The users or roles that may read the records."
  type        = list(string)
}

data "aws_caller_identity" "current" {}

# A pod in the cluster adds the records, without stored keys (EKS Pod Identity).
data "aws_iam_policy_document" "writer_trust" {
  statement {
    actions = ["sts:AssumeRole", "sts:TagSession"]

    principals {
      type        = "Service"
      identifiers = ["pods.eks.amazonaws.com"]
    }
  }
}

resource "aws_eks_pod_identity_association" "writer" {
  cluster_name    = var.eks_cluster_name
  namespace       = "apps"
  service_account = "audit-archive"
  role_arn        = module.archive.writer_role_arn
}

# People read them, after signing in with a second factor.
data "aws_iam_policy_document" "reader_trust" {
  statement {
    actions = ["sts:AssumeRole"]

    principals {
      type        = "AWS"
      identifiers = var.auditor_arns
    }

    condition {
      test     = "Bool"
      variable = "aws:MultiFactorAuthPresent"
      values   = ["true"]
    }
  }
}

module "archive" {
  source = "../.."

  bucket_name         = "mcp-gateway-audit-${data.aws_caller_identity.current.account_id}"
  retention_days      = 365
  delete_after_days   = 730
  writer_trust_policy = data.aws_iam_policy_document.writer_trust.json
  reader_trust_policy = data.aws_iam_policy_document.reader_trust.json
}

output "bucket_name" {
  value = module.archive.bucket_name
}

output "reader_role_arn" {
  value = module.archive.reader_role_arn
}
