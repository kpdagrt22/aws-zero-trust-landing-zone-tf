# Checks what the two state policies allow. Runs without an AWS account.

provider "aws" {
  region                      = "ap-south-1"
  access_key                  = "test"
  secret_key                  = "test"
  skip_credentials_validation = true
  skip_metadata_api_check     = true
  skip_requesting_account_id  = true
}

override_data {
  target = data.aws_caller_identity.current
  values = { account_id = "111122223333" }
}

override_resource {
  target          = aws_s3_bucket.state
  override_during = plan
  values          = { arn = "arn:aws:s3:::state-bucket" }
}

run "plan_policy_cannot_write_the_state" {
  command = plan

  assert {
    condition = toset(flatten([
      for s in data.aws_iam_policy_document.state_plan.statement : s.actions
      if contains(s.resources, "arn:aws:s3:::state-bucket/state/*")
    ])) == toset(["s3:GetObject"])
    error_message = "The plan policy may only read state objects."
  }

  assert {
    condition = alltrue([
      for s in data.aws_iam_policy_document.state_plan.statement : alltrue([
        for r in s.resources : endswith(r, ".tflock")
      ])
      if contains(s.actions, "s3:PutObject") || contains(s.actions, "s3:DeleteObject")
    ])
    error_message = "The plan policy may only write lock files to the bucket."
  }

  assert {
    condition = toset(flatten([
      for s in data.aws_iam_policy_document.state_plan.statement : s.actions
      if contains(s.resources, "arn:aws:s3:::state-bucket/state/*.tflock")
    ])) == toset(["s3:PutObject", "s3:DeleteObject"])
    error_message = "Without the lock file, the plan role cannot plan."
  }
}

run "apply_policy_can_write_the_state" {
  command = plan

  assert {
    condition = toset(flatten([
      for s in data.aws_iam_policy_document.state_access.statement : s.actions
      if contains(s.resources, "arn:aws:s3:::state-bucket/state/*")
    ])) == toset(["s3:GetObject", "s3:PutObject", "s3:DeleteObject"])
    error_message = "The apply policy must be able to read and write state objects."
  }
}

run "the_lock_needs_no_table" {
  command = plan

  override_resource {
    target          = aws_s3_bucket.state
    override_during = plan
    values          = { arn = "arn:aws:s3:::state-bucket", bucket = "state-bucket" }
  }

  assert {
    condition = length(aws_dynamodb_table.lock) == 0 && alltrue([
      for s in concat(data.aws_iam_policy_document.state_access.statement, data.aws_iam_policy_document.state_plan.statement) :
      alltrue([for a in s.actions : startswith(a, "s3:")])
    ])
    error_message = "A new setup needs neither a table nor rights for one."
  }

  assert {
    condition     = strcontains(output.backend_hcl, "use_lockfile = true") && !strcontains(output.backend_hcl, "dynamodb_table")
    error_message = "The other stacks must lock with a file in S3."
  }
}

# For setups from before v0.2.0: both locks at once, until everybody uses the new one.
run "while_you_move" {
  command = plan

  variables {
    lock_table_name = "aws-zero-trust-tf-locks"
  }

  override_resource {
    target          = aws_dynamodb_table.lock
    override_during = plan
    values          = { arn = "arn:aws:dynamodb:ap-south-1:111122223333:table/aws-zero-trust-tf-locks" }
  }

  assert {
    condition = (
      strcontains(output.backend_hcl, "use_lockfile = true") &&
      strcontains(output.backend_hcl, "dynamodb_table = \"aws-zero-trust-tf-locks\"")
    )
    error_message = "Terraform must take both locks. With only the new one, somebody with the old settings could write at the same time."
  }

  assert {
    condition = toset(flatten([
      for s in data.aws_iam_policy_document.state_access.statement : s.actions
      if contains(s.resources, "arn:aws:dynamodb:ap-south-1:111122223333:table/aws-zero-trust-tf-locks")
    ])) == toset(["dynamodb:GetItem", "dynamodb:PutItem", "dynamodb:DeleteItem"])
    error_message = "The apply policy must still be able to use the table."
  }

  assert {
    condition = alltrue([
      for s in data.aws_iam_policy_document.state_plan.statement : anytrue([
        for c in s.condition :
        c.test == "ForAllValues:StringNotLike" && c.variable == "dynamodb:LeadingKeys" && contains(c.values, "*-md5")
      ])
      if contains(s.actions, "dynamodb:PutItem") || contains(s.actions, "dynamodb:DeleteItem")
    ])
    error_message = "The plan policy must not change the state checksums in the lock table."
  }
}
