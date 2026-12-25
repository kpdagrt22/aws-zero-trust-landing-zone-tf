data "aws_partition" "current" {}
data "aws_caller_identity" "current" {}
data "aws_region" "current" {}

locals {
  account_id = data.aws_caller_identity.current.account_id
  partition  = data.aws_partition.current.partition
  region     = data.aws_region.current.region
  repo_subject = (
    var.github_owner_id != null && var.github_repository_id != null
    ? "repo:${var.github_org}@${var.github_owner_id}/${var.github_repo}@${var.github_repository_id}"
    : "repo:${var.github_org}/${var.github_repo}"
  )
  plan_subject       = "${local.repo_subject}:*"
  apply_subject      = "${local.repo_subject}:ref:refs/heads/${var.allowed_apply_branch}"
  oidc_provider_arn  = var.create_oidc_provider ? aws_iam_openid_connect_provider.github[0].arn : var.existing_oidc_provider_arn
  oidc_provider_name = "github-actions-oidc"
}

# thumbprint_list is optional+computed in hashicorp/aws 6.75.0; AWS natively trusts GitHub's OIDC root CA.
resource "aws_iam_openid_connect_provider" "github" {
  count = var.create_oidc_provider ? 1 : 0

  url            = "https://token.actions.githubusercontent.com"
  client_id_list = ["sts.amazonaws.com"]
  tags           = merge(var.tags, { Name = local.oidc_provider_name })
}

data "aws_iam_policy_document" "plan_trust" {
  statement {
    sid     = "AllowGitHubActionsPlan"
    effect  = "Allow"
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [local.oidc_provider_arn]
    }

    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"
      values   = ["sts.amazonaws.com"]
    }

    condition {
      test     = "StringLike"
      variable = "token.actions.githubusercontent.com:sub"
      values   = [local.plan_subject]
    }
  }
}

data "aws_iam_policy_document" "apply_trust" {
  statement {
    sid     = "AllowGitHubActionsApplyFromAllowedBranch"
    effect  = "Allow"
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [local.oidc_provider_arn]
    }

    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"
      values   = ["sts.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:sub"
      values   = [local.apply_subject]
    }
  }
}

data "aws_iam_policy_document" "cicd_permissions_boundary" {
  # S3 bucket configuration for landing-zone buckets named aws-zero-trust-*.
  statement {
    effect = "Allow"

    actions = [
      "s3:CreateBucket",
      "s3:DeleteBucket",
      "s3:GetBucketLocation",
      "s3:GetBucketOwnershipControls",
      "s3:GetBucketPolicy",
      "s3:GetBucketPublicAccessBlock",
      "s3:GetBucketTagging",
      "s3:GetBucketVersioning",
      "s3:GetEncryptionConfiguration",
      "s3:GetLifecycleConfiguration",
      "s3:ListBucket",
      "s3:PutBucketOwnershipControls",
      "s3:PutBucketPolicy",
      "s3:PutBucketPublicAccessBlock",
      "s3:PutBucketTagging",
      "s3:PutBucketVersioning",
      "s3:PutEncryptionConfiguration",
      "s3:PutLifecycleConfiguration",
      "s3:DeleteBucketPolicy",
    ]

    resources = ["arn:${local.partition}:s3:::aws-zero-trust-*"]
  }

  # S3 object access for landing-zone buckets; state keys remain under state/.
  statement {
    effect = "Allow"

    actions = [
      "s3:AbortMultipartUpload",
      "s3:DeleteObject",
      "s3:GetObject",
      "s3:PutObject",
    ]

    resources = ["arn:${local.partition}:s3:::aws-zero-trust-*/*"]
  }

  # DynamoDB tables for state locking, cost guardrails, and landing-zone workloads.
  statement {
    effect = "Allow"

    actions = [
      "dynamodb:CreateTable",
      "dynamodb:DeleteTable",
      "dynamodb:DescribeContinuousBackups",
      "dynamodb:DescribeTable",
      "dynamodb:DescribeTimeToLive",
      "dynamodb:GetItem",
      "dynamodb:ListTagsOfResource",
      "dynamodb:PutItem",
      "dynamodb:TagResource",
      "dynamodb:UntagResource",
      "dynamodb:UpdateContinuousBackups",
      "dynamodb:UpdateTable",
      "dynamodb:UpdateTimeToLive",
      "dynamodb:DeleteItem",
    ]

    resources = ["arn:${local.partition}:dynamodb:${local.region}:${local.account_id}:table/aws-zero-trust-*"]
  }

  # KMS key and alias management, plus cryptographic operations for landing-zone keys.
  statement {
    effect = "Allow"

    actions = [
      "kms:CreateAlias",
      "kms:Decrypt",
      "kms:DeleteAlias",
      "kms:DescribeKey",
      "kms:EnableKeyRotation",
      "kms:Encrypt",
      "kms:GenerateDataKey",
      "kms:GetKeyPolicy",
      "kms:GetKeyRotationStatus",
      "kms:ListResourceTags",
      "kms:TagResource",
      "kms:UntagResource",
      "kms:UpdateAlias",
    ]

    resources = [
      "arn:${local.partition}:kms:${local.region}:${local.account_id}:key/*",
      "arn:${local.partition}:kms:${local.region}:${local.account_id}:alias/aws-zero-trust-*",
    ]
  }

  # Regional account-level operations: KMS key creation, Config, Security Hub, GuardDuty
  # detector creation, EC2/CloudTrail/Logs reads. Regional services only; gated by region.
  statement {
    effect = "Allow"

    actions = [
      "cloudtrail:DescribeTrails",
      "config:Describe*",
      "config:Get*",
      "config:List*",
      "ec2:DescribeSecurityGroups",
      "ec2:DescribeSubnets",
      "ec2:DescribeTags",
      "ec2:DescribeRouteTables",
      "ec2:DescribeVpcEndpoints",
      "ec2:DescribeVpcs",
      "guardduty:CreateDetector",
      "guardduty:ListDetectors",
      "kms:CreateKey",
      "logs:DescribeLogGroups",
      "securityhub:BatchEnableStandards",
      "securityhub:DescribeHub",
      "securityhub:DescribeStandards",
      "securityhub:EnableSecurityHub",
      "securityhub:GetEnabledStandards",
      "securityhub:GetFindings",
      "securityhub:ListEnabledProductsForImport",
      "securityhub:ListTagsForResource",
      "securityhub:TagResource",
      "securityhub:UntagResource",
    ]

    resources = ["*"]

    condition {
      test     = "StringEquals"
      variable = "aws:RequestedRegion"
      values   = [local.region]
    }
  }

  # EC2/VPC networking resources for private-by-default landing-zone networks.
  statement {
    effect = "Allow"

    actions = [
      "ec2:AssociateRouteTable",
      "ec2:AuthorizeSecurityGroupEgress",
      "ec2:AuthorizeSecurityGroupIngress",
      "ec2:CreateRoute",
      "ec2:CreateRouteTable",
      "ec2:CreateSecurityGroup",
      "ec2:CreateSubnet",
      "ec2:CreateTags",
      "ec2:CreateVpc",
      "ec2:CreateVpcEndpoint",
      "ec2:DeleteRoute",
      "ec2:DeleteRouteTable",
      "ec2:DeleteSecurityGroup",
      "ec2:DeleteSubnet",
      "ec2:DeleteTags",
      "ec2:DeleteVpc",
      "ec2:DeleteVpcEndpoints",
      "ec2:DisassociateRouteTable",
      "ec2:ModifyVpcAttribute",
      "ec2:RevokeSecurityGroupEgress",
      "ec2:RevokeSecurityGroupIngress",
    ]

    resources = [
      "arn:${local.partition}:ec2:${local.region}:${local.account_id}:route-table/*",
      "arn:${local.partition}:ec2:${local.region}:${local.account_id}:security-group/*",
      "arn:${local.partition}:ec2:${local.region}:${local.account_id}:subnet/*",
      "arn:${local.partition}:ec2:${local.region}:${local.account_id}:vpc-endpoint/*",
      "arn:${local.partition}:ec2:${local.region}:${local.account_id}:vpc/*",
    ]
  }

  # CloudTrail trail management for landing-zone trails named aws-zero-trust-*.
  statement {
    effect = "Allow"

    actions = [
      "cloudtrail:AddTags",
      "cloudtrail:CreateTrail",
      "cloudtrail:GetEventSelectors",
      "cloudtrail:GetTrail",
      "cloudtrail:GetTrailStatus",
      "cloudtrail:ListTags",
      "cloudtrail:StartLogging",
    ]

    resources = ["arn:${local.partition}:cloudtrail:${local.region}:${local.account_id}:trail/aws-zero-trust-*"]
  }

  # CloudWatch Logs groups for centralized landing-zone logging.
  statement {
    effect = "Allow"

    actions = [
      "logs:CreateLogGroup",
      "logs:ListTagsForResource",
      "logs:TagResource",
    ]

    resources = ["arn:${local.partition}:logs:${local.region}:${local.account_id}:log-group:/aws/aws-zero-trust/*"]
  }

  # GuardDuty detector read, finding, and tagging operations. Mutating actions are denied below.
  statement {
    effect = "Allow"

    actions = [
      "guardduty:GetDetector",
      "guardduty:GetFindings",
      "guardduty:ListFindings",
      "guardduty:ListTagsForResource",
      "guardduty:TagResource",
      "guardduty:UntagResource",
    ]

    resources = ["arn:${local.partition}:guardduty:${local.region}:${local.account_id}:detector/*"]
  }

  # SNS topics and subscriptions for Budgets and security alerts named aws-zero-trust-*.
  statement {
    effect = "Allow"

    actions = [
      "sns:CreateTopic",
      "sns:DeleteTopic",
      "sns:GetSubscriptionAttributes",
      "sns:GetTopicAttributes",
      "sns:ListTagsForResource",
      "sns:SetSubscriptionAttributes",
      "sns:SetTopicAttributes",
      "sns:Subscribe",
      "sns:TagResource",
      "sns:Unsubscribe",
      "sns:UntagResource",
    ]

    resources = [
      "arn:${local.partition}:sns:${local.region}:${local.account_id}:aws-zero-trust-*",
      "arn:${local.partition}:sns:${local.region}:${local.account_id}:aws-zero-trust-*:*",
    ]
  }

  # Global/account-level actions: Budgets, IAM read-only, and STS identity.
  # Global services route to us-east-1, so scope with PrincipalAccount, not RequestedRegion.
  statement {
    effect = "Allow"

    actions = [
      "budgets:Describe*",
      "budgets:List*",
      "budgets:ModifyBudget",
      "budgets:ViewBudget",
      "iam:Get*",
      "iam:List*",
      "sts:GetCallerIdentity",
    ]

    resources = ["*"]

    condition {
      test     = "StringEquals"
      variable = "aws:PrincipalAccount"
      values   = [local.account_id]
    }
  }

  # Explicitly deny account, billing, organization, and static IAM user takeover paths.
  statement {
    effect = "Deny"

    actions = [
      "account:CloseAccount",
      "account:DisableRegion",
      "account:EnableRegion",
      "aws-portal:ModifyAccount",
      "aws-portal:ModifyBilling",
      "aws-portal:ModifyPaymentMethods",
      "iam:CreateAccessKey",
      "iam:CreateLoginProfile",
      "iam:CreateUser",
      "iam:UpdateLoginProfile",
      "organizations:AcceptHandshake",
      "organizations:CloseAccount",
      "organizations:LeaveOrganization",
      "organizations:RemoveAccountFromOrganization",
    ]

    resources = ["*"]
  }

  # Explicitly deny disabling, weakening, or deleting audit, detection, and encryption controls.
  # An admin makes these changes from a workstation.
  statement {
    effect = "Deny"

    actions = [
      "cloudtrail:DeleteEventDataStore",
      "cloudtrail:DeleteTrail",
      "cloudtrail:PutEventSelectors",
      "cloudtrail:StopLogging",
      "cloudtrail:UpdateTrail",
      "config:Delete*",
      "config:Put*",
      "config:Stop*",
      "guardduty:DeleteDetector",
      "guardduty:DisassociateFromAdministratorAccount",
      "guardduty:DisassociateFromMasterAccount",
      "guardduty:StopMonitoringMembers",
      "guardduty:UpdateDetector",
      "kms:DeleteImportedKeyMaterial",
      "kms:DisableKey",
      "kms:PutKeyPolicy",
      "kms:ScheduleKeyDeletion",
      "logs:Delete*",
      "logs:PutRetentionPolicy",
      "securityhub:BatchDisableStandards",
      "securityhub:DeleteFindingAggregator",
      "securityhub:DeleteInsights",
      "securityhub:DisableImportFindingsForProduct",
      "securityhub:DisableSecurityHub",
      "securityhub:DisassociateFromAdministratorAccount",
      "securityhub:DisassociateFromMasterAccount",
    ]

    resources = ["*"]
  }

  # CloudTrail and Config deliver their logs to this bucket. The pattern matches the bucket and its objects.
  statement {
    effect    = "Deny"
    actions   = ["s3:Delete*", "s3:Put*"]
    resources = ["arn:${local.partition}:s3:::aws-zero-trust-audit-*"]
  }
}

resource "aws_iam_policy" "cicd_permissions_boundary" {
  name        = var.permissions_boundary_name
  description = "Permissions boundary for GitHub Actions Terraform plan and apply roles."
  policy      = data.aws_iam_policy_document.cicd_permissions_boundary.minified_json
  tags        = merge(var.tags, { Name = var.permissions_boundary_name })
}

resource "aws_iam_role" "plan" {
  name                 = var.plan_role_name
  description          = "Read-only Terraform plan role assumed by GitHub Actions via OIDC."
  max_session_duration = var.max_session_duration
  permissions_boundary = aws_iam_policy.cicd_permissions_boundary.arn
  assume_role_policy   = data.aws_iam_policy_document.plan_trust.json
  tags                 = merge(var.tags, { Name = var.plan_role_name })
}

resource "aws_iam_role" "apply" {
  name                 = var.apply_role_name
  description          = "Terraform apply role assumed by GitHub Actions via OIDC from the allowed branch only."
  max_session_duration = var.max_session_duration
  permissions_boundary = aws_iam_policy.cicd_permissions_boundary.arn
  assume_role_policy   = data.aws_iam_policy_document.apply_trust.json
  tags                 = merge(var.tags, { Name = var.apply_role_name })
}

resource "aws_iam_role_policy_attachment" "plan_read_only" {
  role       = aws_iam_role.plan.name
  policy_arn = "arn:${local.partition}:iam::aws:policy/ReadOnlyAccess"
}

resource "aws_iam_role_policy_attachment" "plan_state_access" {
  count = var.state_plan_policy_arn != null ? 1 : 0

  role       = aws_iam_role.plan.name
  policy_arn = var.state_plan_policy_arn
}

resource "aws_iam_role_policy_attachment" "apply_state_access" {
  count = var.state_access_policy_arn != null ? 1 : 0

  role       = aws_iam_role.apply.name
  policy_arn = var.state_access_policy_arn
}
