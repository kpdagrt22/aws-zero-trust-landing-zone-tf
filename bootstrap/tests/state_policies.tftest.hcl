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

override_resource {
  target          = aws_dynamodb_table.lock
  override_during = plan
  values          = { arn = "arn:aws:dynamodb:ap-south-1:111122223333:table/locks" }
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
