# Checks the lock, both roles and the bucket policy. Runs without an AWS account.

provider "aws" {
  region                      = "ap-south-1"
  access_key                  = "test"
  secret_key                  = "test"
  skip_credentials_validation = true
  skip_metadata_api_check     = true
  skip_requesting_account_id  = true
}

override_resource {
  target          = aws_s3_bucket.archive
  override_during = plan
  values          = { arn = "arn:aws:s3:::archive" }
}

override_resource {
  target          = aws_iam_role.writer
  override_during = plan
  values          = { arn = "arn:aws:iam::111122223333:role/archive-writer" }
}

override_resource {
  target          = aws_iam_role.reader
  override_during = plan
  values          = { arn = "arn:aws:iam::111122223333:role/archive-reader" }
}

variables {
  bucket_name         = "archive"
  writer_trust_policy = "{\"Version\":\"2012-10-17\",\"Statement\":[]}"
  reader_trust_policy = "{\"Version\":\"2012-10-17\",\"Statement\":[]}"
}

run "the_lock" {
  command = plan

  assert {
    condition     = aws_s3_bucket.archive.object_lock_enabled
    error_message = "The bucket needs Object Lock. It cannot be added later without a new bucket."
  }

  assert {
    condition = (
      aws_s3_bucket_object_lock_configuration.archive.rule[0].default_retention[0].mode == "GOVERNANCE" &&
      aws_s3_bucket_object_lock_configuration.archive.rule[0].default_retention[0].days == 365
    )
    error_message = "Without other settings, each new record is locked for a year in the mode that can be undone."
  }

  assert {
    condition     = length(aws_s3_bucket_lifecycle_configuration.archive.rule[0].expiration) == 0
    error_message = "Without delete_after_days, nothing may delete records."
  }
}

run "the_strict_lock" {
  command = plan

  variables {
    lock_mode         = "COMPLIANCE"
    retention_days    = 2555
    delete_after_days = 2556
  }

  assert {
    condition = (
      aws_s3_bucket_object_lock_configuration.archive.rule[0].default_retention[0].mode == "COMPLIANCE" &&
      aws_s3_bucket_object_lock_configuration.archive.rule[0].default_retention[0].days == 2555
    )
    error_message = "The settings must reach the lock."
  }

  assert {
    condition     = aws_s3_bucket_lifecycle_configuration.archive.rule[0].expiration[0].days == 2556
    error_message = "Records must be deleted after delete_after_days."
  }
}

run "what_each_role_may_do" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:ap-south-1:111122223333:key/abc"
  }

  assert {
    condition = toset(flatten([for s in data.aws_iam_policy_document.writer.statement : s.actions])) == toset([
      "s3:PutObject", "s3:AbortMultipartUpload", "kms:GenerateDataKey", "kms:Decrypt",
    ])
    error_message = "The writer may only add records."
  }

  assert {
    condition = toset(flatten([for s in data.aws_iam_policy_document.reader.statement : s.actions])) == toset([
      "s3:GetObject", "s3:GetObjectVersion", "s3:GetObjectRetention", "s3:ListBucket", "s3:ListBucketVersions", "kms:Decrypt",
    ])
    error_message = "The reader may only read records."
  }

  assert {
    condition = alltrue([
      for s in concat(data.aws_iam_policy_document.writer.statement, data.aws_iam_policy_document.reader.statement) : alltrue([
        for r in s.resources : contains(["arn:aws:s3:::archive", "arn:aws:s3:::archive/*", "arn:aws:kms:ap-south-1:111122223333:key/abc"], r)
      ])
    ])
    error_message = "Both roles may only touch this bucket and its key."
  }
}

# Everybody else in the account, such as an administrator who has s3:*.
run "what_the_bucket_refuses" {
  command = plan

  assert {
    condition = join(", ", [
      for c in [
        # who, what
        ["admin", "s3:PutObject"],
        ["admin", "s3:GetObject"],
        ["admin", "s3:GetObjectVersion"],
        ["admin", "s3:DeleteObject"],
        ["admin", "s3:DeleteObjectVersion"],
        ["admin", "s3:BypassGovernanceRetention"],
        ["admin", "s3:PutObjectRetention"],
        ["admin", "s3:PutObjectLegalHold"],
        ["archive-writer", "s3:GetObject"],
        ["archive-writer", "s3:GetObjectVersion"],
        ["archive-writer", "s3:DeleteObject"],
        ["archive-writer", "s3:DeleteObjectVersion"],
        ["archive-writer", "s3:PutObjectRetention"],
        ["archive-reader", "s3:PutObject"],
        ["archive-reader", "s3:DeleteObject"],
        ["archive-reader", "s3:DeleteObjectVersion"],
      ] : join(" ", c)
      if !anytrue([
        for s in data.aws_iam_policy_document.bucket.statement :
        s.effect == "Deny" && contains(s.actions, c[1]) && contains(s.resources, "arn:aws:s3:::archive/*") && alltrue([
          for condition in s.condition :
          condition.test == "ArnNotEquals" && condition.variable == "aws:PrincipalArn" &&
          !contains(condition.values, "arn:aws:iam::111122223333:role/${c[0]}")
        ])
      ])
    ]) == ""
    error_message = "The bucket policy must refuse all of these."
  }

  # The other way round: it must not lock out the two roles.
  assert {
    condition = join(", ", [
      for c in [
        ["archive-writer", "s3:PutObject"],
        ["archive-reader", "s3:GetObject"],
        ["archive-reader", "s3:GetObjectVersion"],
      ] : join(" ", c)
      if anytrue([
        for s in data.aws_iam_policy_document.bucket.statement :
        s.effect == "Deny" && contains(s.actions, c[1]) && alltrue([
          for condition in s.condition :
          condition.test == "ArnNotEquals" && !contains(condition.values, "arn:aws:iam::111122223333:role/${c[0]}")
        ])
      ])
    ]) == ""
    error_message = "The bucket policy must not refuse what the two roles are for."
  }
}

run "deleting_before_the_lock_ends" {
  command = plan

  variables {
    delete_after_days = 365
  }

  expect_failures = [var.delete_after_days]
}

run "a_lock_mode_with_a_typo" {
  command = plan

  variables {
    lock_mode = "governance"
  }

  expect_failures = [var.lock_mode]
}
