data "aws_partition" "current" {}
data "aws_caller_identity" "current" {}
data "aws_region" "current" {}

locals {
  account_id                  = data.aws_caller_identity.current.account_id
  partition                   = data.aws_partition.current.partition
  region                      = data.aws_region.current.region
  audit_bucket_name           = "${var.name_prefix}-audit-${var.environment}-${local.account_id}-${local.region}"
  trail_name                  = "${var.name_prefix}-${var.environment}-trail"
  trail_arn                   = "arn:${local.partition}:cloudtrail:${local.region}:${local.account_id}:trail/${local.trail_name}"
  config_recorder_name        = "${var.name_prefix}-${var.environment}-config-recorder"
  config_delivery_channel     = "${var.name_prefix}-${var.environment}-config-delivery"
  cloudtrail_log_group_name   = "/aws/${var.name_prefix}/${var.environment}/cloudtrail"
  cloudtrail_role_name        = "${var.name_prefix}-${var.environment}-cloudtrail-logs"
  config_role_name            = "${var.name_prefix}-${var.environment}-config"
  cis_standard_arn            = "arn:${local.partition}:securityhub:${local.region}::standards/cis-aws-foundations-benchmark/v/3.0.0"
  fsbp_standard_arn           = "arn:${local.partition}:securityhub:${local.region}::standards/aws-foundational-security-best-practices/v/1.0.0"
  cloudtrail_audit_prefix_arn = "${aws_s3_bucket.audit.arn}/cloudtrail/AWSLogs/${local.account_id}/*"
  config_audit_prefix_arn     = "${aws_s3_bucket.audit.arn}/config/AWSLogs/${local.account_id}/Config/*"
}

# Shared hardened audit bucket for CloudTrail and AWS Config logs.
resource "aws_s3_bucket" "audit" {
  #checkov:skip=CKV_AWS_18:Intentional - avoids a second cost-bearing access-log bucket in the ephemeral lab; CloudTrail and AWS Config deliver audit records to this bucket.
  #checkov:skip=CKV_AWS_144:Intentional - single-region ephemeral lab omits cross-region replication; versioning is enabled.
  #checkov:skip=CKV2_AWS_62:Intentional - S3 event notifications are omitted to avoid an extra event pipeline in the ephemeral lab; GuardDuty, Security Hub, and CloudTrail CloudWatch Logs are the detection path.
  bucket        = local.audit_bucket_name
  force_destroy = var.force_destroy_log_buckets

  tags = merge(var.tags, { Name = local.audit_bucket_name })
}

resource "aws_s3_bucket_ownership_controls" "audit" {
  bucket = aws_s3_bucket.audit.id

  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

resource "aws_s3_bucket_public_access_block" "audit" {
  bucket                  = aws_s3_bucket.audit.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true

  depends_on = [aws_s3_bucket_ownership_controls.audit]
}

resource "aws_s3_bucket_versioning" "audit" {
  bucket = aws_s3_bucket.audit.id

  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "audit" {
  bucket = aws_s3_bucket.audit.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm     = "aws:kms"
      kms_master_key_id = var.kms_key_arn
    }

    bucket_key_enabled = true
  }
}

resource "aws_s3_bucket_lifecycle_configuration" "audit" {
  bucket = aws_s3_bucket.audit.id

  rule {
    id     = "abort-incomplete-multipart-uploads"
    status = "Enabled"

    filter {}

    abort_incomplete_multipart_upload {
      days_after_initiation = 7
    }
  }

  rule {
    id     = "expire-noncurrent-log-versions"
    status = "Enabled"

    filter {}

    noncurrent_version_expiration {
      noncurrent_days = 90
    }
  }

  depends_on = [aws_s3_bucket_versioning.audit]
}

data "aws_iam_policy_document" "audit_bucket" {
  statement {
    sid    = "DenyInsecureTransport"
    effect = "Deny"

    principals {
      type        = "*"
      identifiers = ["*"]
    }

    actions = ["s3:*"]

    resources = [
      aws_s3_bucket.audit.arn,
      "${aws_s3_bucket.audit.arn}/*",
    ]

    condition {
      test     = "Bool"
      variable = "aws:SecureTransport"
      values   = ["false"]
    }
  }

  statement {
    sid    = "AllowCloudTrailBucketAclCheck"
    effect = "Allow"

    principals {
      type        = "Service"
      identifiers = ["cloudtrail.amazonaws.com"]
    }

    actions   = ["s3:GetBucketAcl"]
    resources = [aws_s3_bucket.audit.arn]

    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [local.account_id]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:SourceArn"
      values   = [local.trail_arn]
    }
  }

  statement {
    sid    = "AllowCloudTrailWrite"
    effect = "Allow"

    principals {
      type        = "Service"
      identifiers = ["cloudtrail.amazonaws.com"]
    }

    actions   = ["s3:PutObject"]
    resources = [local.cloudtrail_audit_prefix_arn]

    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [local.account_id]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:SourceArn"
      values   = [local.trail_arn]
    }

    condition {
      test     = "StringEquals"
      variable = "s3:x-amz-acl"
      values   = ["bucket-owner-full-control"]
    }
  }

  statement {
    sid    = "AllowConfigBucketAclCheck"
    effect = "Allow"

    principals {
      type        = "Service"
      identifiers = ["config.amazonaws.com"]
    }

    actions   = ["s3:GetBucketAcl"]
    resources = [aws_s3_bucket.audit.arn]

    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [local.account_id]
    }
  }

  statement {
    sid    = "AllowConfigBucketExistenceCheck"
    effect = "Allow"

    principals {
      type        = "Service"
      identifiers = ["config.amazonaws.com"]
    }

    actions   = ["s3:ListBucket"]
    resources = [aws_s3_bucket.audit.arn]

    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [local.account_id]
    }
  }

  statement {
    sid    = "AllowConfigWrite"
    effect = "Allow"

    principals {
      type        = "Service"
      identifiers = ["config.amazonaws.com"]
    }

    actions   = ["s3:PutObject"]
    resources = [local.config_audit_prefix_arn]

    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [local.account_id]
    }

    condition {
      test     = "StringEquals"
      variable = "s3:x-amz-acl"
      values   = ["bucket-owner-full-control"]
    }
  }
}

resource "aws_s3_bucket_policy" "audit" {
  bucket = aws_s3_bucket.audit.id
  policy = data.aws_iam_policy_document.audit_bucket.json

  depends_on = [aws_s3_bucket_public_access_block.audit]
}

# CloudTrail CloudWatch Logs group and scoped delivery role.
resource "aws_cloudwatch_log_group" "cloudtrail" {
  #checkov:skip=CKV_AWS_338:Intentional - the ephemeral lab retains CloudTrail CloudWatch Logs for fewer than 365 days to cap logging cost; the production baseline uses at least 365 days.
  name              = local.cloudtrail_log_group_name
  retention_in_days = var.log_retention_days
  kms_key_id        = var.kms_key_arn

  tags = merge(var.tags, { Name = local.cloudtrail_log_group_name })
}

data "aws_iam_policy_document" "cloudtrail_assume_role" {
  statement {
    sid     = "AllowCloudTrailAssumeRole"
    effect  = "Allow"
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["cloudtrail.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [local.account_id]
    }

    condition {
      test     = "ArnLike"
      variable = "aws:SourceArn"
      values   = [local.trail_arn]
    }
  }
}

resource "aws_iam_role" "cloudtrail_logs" {
  name               = local.cloudtrail_role_name
  description        = "IAM role used by CloudTrail to publish logs to the encrypted CloudWatch log group."
  assume_role_policy = data.aws_iam_policy_document.cloudtrail_assume_role.json

  tags = merge(var.tags, { Name = local.cloudtrail_role_name })
}

data "aws_iam_policy_document" "cloudtrail_logs_permissions" {
  statement {
    sid    = "WriteCloudTrailLogs"
    effect = "Allow"

    actions = [
      "logs:CreateLogStream",
      "logs:PutLogEvents",
    ]

    resources = ["${aws_cloudwatch_log_group.cloudtrail.arn}:*"]
  }
}

resource "aws_iam_role_policy" "cloudtrail_logs" {
  name   = local.cloudtrail_role_name
  role   = aws_iam_role.cloudtrail_logs.id
  policy = data.aws_iam_policy_document.cloudtrail_logs_permissions.json
}

resource "aws_cloudtrail" "main" {
  #checkov:skip=CKV_AWS_252:Intentional - CloudTrail SNS log-file delivery notifications are omitted from the ephemeral lab to avoid an extra notification pipeline; GuardDuty, Security Hub, and CloudTrail CloudWatch Logs remain the detection path.
  count = var.enable_cloudtrail ? 1 : 0

  name                          = local.trail_name
  s3_bucket_name                = aws_s3_bucket.audit.id
  s3_key_prefix                 = "cloudtrail"
  include_global_service_events = true
  is_multi_region_trail         = true
  enable_log_file_validation    = true
  enable_logging                = true
  kms_key_id                    = var.kms_key_arn
  cloud_watch_logs_group_arn    = "${aws_cloudwatch_log_group.cloudtrail.arn}:*"
  cloud_watch_logs_role_arn     = aws_iam_role.cloudtrail_logs.arn

  event_selector {
    include_management_events = true
    read_write_type           = "All"
  }

  tags = merge(var.tags, { Name = local.trail_name })

  depends_on = [aws_s3_bucket_policy.audit, aws_iam_role_policy.cloudtrail_logs]
}

resource "aws_guardduty_detector" "main" {
  #checkov:skip=CKV2_AWS_3:Intentional - this single-account ephemeral lab does not configure an AWS Organizations GuardDuty delegated administrator; org-wide auto-enable belongs in the multi-account production upgrade path.
  count = var.enable_guardduty ? 1 : 0

  enable                       = true
  finding_publishing_frequency = "SIX_HOURS"

  tags = merge(var.tags, { Name = "${var.name_prefix}-${var.environment}-guardduty" })
}

# AWS Config role, scoped delivery policy, recorder, delivery channel, and status.
data "aws_iam_policy_document" "config_assume_role" {
  statement {
    sid     = "AllowConfigAssumeRole"
    effect  = "Allow"
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["config.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [local.account_id]
    }
  }
}

resource "aws_iam_role" "config" {
  count = var.enable_config ? 1 : 0

  name               = local.config_role_name
  description        = "IAM role used by AWS Config to record configuration and deliver history to the audit bucket."
  assume_role_policy = data.aws_iam_policy_document.config_assume_role.json

  tags = merge(var.tags, { Name = local.config_role_name })
}

resource "aws_iam_role_policy_attachment" "config_managed" {
  count = var.enable_config ? 1 : 0

  role       = aws_iam_role.config[0].name
  policy_arn = "arn:${local.partition}:iam::aws:policy/service-role/AWS_ConfigRole"
}

data "aws_iam_policy_document" "config_delivery" {
  statement {
    sid       = "ConfigBucketAclCheck"
    effect    = "Allow"
    actions   = ["s3:GetBucketAcl"]
    resources = [aws_s3_bucket.audit.arn]
  }

  statement {
    sid       = "ConfigBucketExistenceCheck"
    effect    = "Allow"
    actions   = ["s3:ListBucket"]
    resources = [aws_s3_bucket.audit.arn]
  }

  statement {
    sid       = "ConfigDelivery"
    effect    = "Allow"
    actions   = ["s3:PutObject"]
    resources = [local.config_audit_prefix_arn]
  }
}

resource "aws_iam_role_policy" "config" {
  count = var.enable_config ? 1 : 0

  name   = "${var.name_prefix}-${var.environment}-config-delivery"
  role   = aws_iam_role.config[0].id
  policy = data.aws_iam_policy_document.config_delivery.json
}

resource "aws_config_configuration_recorder" "main" {
  count = var.enable_config ? 1 : 0

  name     = local.config_recorder_name
  role_arn = aws_iam_role.config[0].arn

  recording_group {
    all_supported                 = true
    include_global_resource_types = true
  }

  depends_on = [aws_iam_role_policy_attachment.config_managed, aws_iam_role_policy.config]
}

resource "aws_config_delivery_channel" "main" {
  count = var.enable_config ? 1 : 0

  name           = local.config_delivery_channel
  s3_bucket_name = aws_s3_bucket.audit.id
  s3_key_prefix  = "config"
  s3_kms_key_arn = var.kms_key_arn

  snapshot_delivery_properties {
    delivery_frequency = "TwentyFour_Hours"
  }

  depends_on = [aws_s3_bucket_policy.audit, aws_iam_role_policy.config, aws_iam_role_policy_attachment.config_managed]
}

resource "aws_config_configuration_recorder_status" "main" {
  count = var.enable_config ? 1 : 0

  name       = aws_config_configuration_recorder.main[0].name
  is_enabled = true

  depends_on = [aws_config_configuration_recorder.main, aws_config_delivery_channel.main]
}

# Security Hub with explicit CIS v3.0.0 and FSBP v1.0.0 subscriptions.
resource "aws_securityhub_account" "main" {
  count = var.enable_security_hub ? 1 : 0

  enable_default_standards  = false
  control_finding_generator = "SECURITY_CONTROL"
  auto_enable_controls      = true
}

resource "aws_securityhub_standards_subscription" "cis" {
  count = var.enable_security_hub ? 1 : 0

  standards_arn = local.cis_standard_arn

  depends_on = [aws_securityhub_account.main]
}

resource "aws_securityhub_standards_subscription" "fsbp" {
  count = var.enable_security_hub ? 1 : 0

  standards_arn = local.fsbp_standard_arn

  depends_on = [aws_securityhub_account.main]
}
