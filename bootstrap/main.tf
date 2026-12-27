data "aws_caller_identity" "current" {}

locals {
  state_prefix             = "state/"
  state_bucket_name        = "${var.state_bucket_prefix}-${data.aws_caller_identity.current.account_id}-${var.aws_region}"
  state_access_policy_name = "${var.state_bucket_prefix}-state-access"
  state_plan_policy_name   = "${var.state_bucket_prefix}-state-plan"
}

resource "aws_s3_bucket" "state" {
  #checkov:skip=CKV_AWS_18:Intentional - single-account bootstrap avoids a second cost-bearing log-archive bucket; access is covered by account-level CloudTrail planned in the audit phase.
  #checkov:skip=CKV_AWS_144:Intentional - single-account, single-region lab omits cross-region replication cost; state is versioned and reproducible from IaC.
  #checkov:skip=CKV_AWS_145:Intentional - bootstrap uses SSE-S3 (AES256) to avoid the recurring KMS CMK charge; KMS CMK upgrade path is documented in bootstrap/README.md.
  #checkov:skip=CKV2_AWS_62:Intentional - event notifications are omitted to avoid extra Lambda/SNS cost in bootstrap; access is covered by account-level CloudTrail planned in the audit phase.
  bucket        = local.state_bucket_name
  force_destroy = false
}

resource "aws_s3_bucket_ownership_controls" "state" {
  bucket = aws_s3_bucket.state.id

  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

resource "aws_s3_bucket_public_access_block" "state" {
  bucket                  = aws_s3_bucket.state.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true

  depends_on = [aws_s3_bucket_ownership_controls.state]
}

resource "aws_s3_bucket_versioning" "state" {
  bucket = aws_s3_bucket.state.id

  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "state" {
  bucket = aws_s3_bucket.state.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_lifecycle_configuration" "state" {
  bucket = aws_s3_bucket.state.id

  rule {
    id     = "expire-noncurrent-state-versions"
    status = "Enabled"

    filter {}

    noncurrent_version_expiration {
      noncurrent_days = 90
    }

    # Each lock leaves a marker behind when it is released.
    expiration {
      expired_object_delete_marker = true
    }
  }

  rule {
    id     = "abort-incomplete-multipart-uploads"
    status = "Enabled"

    filter {}

    abort_incomplete_multipart_upload {
      days_after_initiation = 7
    }
  }

  depends_on = [aws_s3_bucket_versioning.state]
}

data "aws_iam_policy_document" "state_bucket_tls_only" {
  statement {
    sid    = "DenyInsecureTransport"
    effect = "Deny"

    principals {
      type        = "*"
      identifiers = ["*"]
    }

    actions = ["s3:*"]

    resources = [
      aws_s3_bucket.state.arn,
      "${aws_s3_bucket.state.arn}/*",
    ]

    condition {
      test     = "Bool"
      variable = "aws:SecureTransport"
      values   = ["false"]
    }
  }
}

resource "aws_s3_bucket_policy" "state" {
  bucket = aws_s3_bucket.state.id
  policy = data.aws_iam_policy_document.state_bucket_tls_only.json

  depends_on = [aws_s3_bucket_public_access_block.state]
}

# Only for setups from before v0.2.0, until everybody uses the lock in S3.
resource "aws_dynamodb_table" "lock" {
  #checkov:skip=CKV_AWS_119:Intentional - bootstrap lock table uses AWS-owned encryption to avoid the recurring KMS CMK charge; KMS CMK upgrade path is documented in bootstrap/README.md.
  count = var.lock_table_name == null ? 0 : 1

  name         = var.lock_table_name
  billing_mode = "PAY_PER_REQUEST"
  hash_key     = "LockID"

  attribute {
    name = "LockID"
    type = "S"
  }

  point_in_time_recovery {
    enabled = true
  }

  server_side_encryption {
    enabled = true
  }
}

data "aws_iam_policy_document" "state_access" {
  statement {
    sid       = "ListStateBucket"
    effect    = "Allow"
    actions   = ["s3:ListBucket"]
    resources = [aws_s3_bucket.state.arn]
  }

  statement {
    sid       = "ReadWriteStateObjects"
    effect    = "Allow"
    actions   = ["s3:GetObject", "s3:PutObject", "s3:DeleteObject"]
    resources = ["${aws_s3_bucket.state.arn}/${local.state_prefix}*"]
  }

  dynamic "statement" {
    for_each = aws_dynamodb_table.lock

    content {
      sid       = "ManageStateLocks"
      effect    = "Allow"
      actions   = ["dynamodb:GetItem", "dynamodb:PutItem", "dynamodb:DeleteItem"]
      resources = [statement.value.arn]
    }
  }
}

resource "aws_iam_policy" "state_access" {
  name = local.state_access_policy_name
  # Terraform replaces a policy to change its description, and AWS refuses that while a role uses it.
  description = "Least-privilege access to the Terraform remote state bucket and DynamoDB lock table."
  policy      = data.aws_iam_policy_document.state_access.json
}

# For `terraform plan`: read the state and take the lock, but never write the state.
data "aws_iam_policy_document" "state_plan" {
  statement {
    sid       = "ListStateBucket"
    effect    = "Allow"
    actions   = ["s3:ListBucket"]
    resources = [aws_s3_bucket.state.arn]
  }

  statement {
    sid       = "ReadStateObjects"
    effect    = "Allow"
    actions   = ["s3:GetObject"]
    resources = ["${aws_s3_bucket.state.arn}/${local.state_prefix}*"]
  }

  # The lock is a file next to the state, with this ending.
  statement {
    sid       = "ManageLockFiles"
    effect    = "Allow"
    actions   = ["s3:PutObject", "s3:DeleteObject"]
    resources = ["${aws_s3_bucket.state.arn}/${local.state_prefix}*.tflock"]
  }

  dynamic "statement" {
    for_each = aws_dynamodb_table.lock

    content {
      sid       = "ReadStateLocks"
      effect    = "Allow"
      actions   = ["dynamodb:GetItem"]
      resources = [statement.value.arn]
    }
  }

  # The table also holds a checksum of each state, with "-md5" at the end of the
  # key. Terraform refuses to work with a state whose checksum is wrong.
  dynamic "statement" {
    for_each = aws_dynamodb_table.lock

    content {
      sid       = "ManageStateLocksButNotChecksums"
      effect    = "Allow"
      actions   = ["dynamodb:PutItem", "dynamodb:DeleteItem"]
      resources = [statement.value.arn]

      condition {
        test     = "ForAllValues:StringNotLike"
        variable = "dynamodb:LeadingKeys"
        values   = ["*-md5"]
      }
    }
  }
}

resource "aws_iam_policy" "state_plan" {
  name        = local.state_plan_policy_name
  description = "Read the Terraform remote state and take the lock, without write access to the state."
  policy      = data.aws_iam_policy_document.state_plan.json
}

resource "aws_iam_role_policy_attachment" "state_access" {
  for_each = toset(var.allowed_role_names)

  role       = each.value
  policy_arn = aws_iam_policy.state_access.arn
}
