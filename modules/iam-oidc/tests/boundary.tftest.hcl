# Checks what the permissions boundary refuses. Runs without an AWS account.

provider "aws" {
  # A long region name, because the policy size limit counts it many times.
  region                      = "ap-southeast-1"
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

variables {
  github_org                 = "octo-org"
  github_repo                = "octo-repo"
  create_oidc_provider       = false
  existing_oidc_provider_arn = "arn:aws:iam::111122223333:oidc-provider/token.actions.githubusercontent.com"
}

run "boundary" {
  command = plan

  assert {
    condition     = length(data.aws_iam_policy_document.cicd_permissions_boundary.minified_json) <= 6144
    error_message = "IAM refuses managed policies with more than 6,144 characters."
  }

  assert {
    condition = join(", ", [
      for c in [
        ["cloudtrail:DeleteTrail", "arn:aws:cloudtrail:ap-southeast-1:111122223333:trail/aws-zero-trust-dev-trail"],
        ["cloudtrail:PutEventSelectors", "arn:aws:cloudtrail:ap-southeast-1:111122223333:trail/aws-zero-trust-dev-trail"],
        ["cloudtrail:StopLogging", "arn:aws:cloudtrail:ap-southeast-1:111122223333:trail/aws-zero-trust-dev-trail"],
        ["cloudtrail:UpdateTrail", "arn:aws:cloudtrail:ap-southeast-1:111122223333:trail/aws-zero-trust-dev-trail"],
        ["config:DeleteConfigurationRecorder", "*"],
        ["config:DeleteDeliveryChannel", "*"],
        ["config:PutConfigurationRecorder", "*"],
        ["config:PutDeliveryChannel", "*"],
        ["config:StopConfigurationRecorder", "*"],
        ["guardduty:DeleteDetector", "arn:aws:guardduty:ap-southeast-1:111122223333:detector/abc"],
        ["guardduty:UpdateDetector", "arn:aws:guardduty:ap-southeast-1:111122223333:detector/abc"],
        ["kms:PutKeyPolicy", "arn:aws:kms:ap-southeast-1:111122223333:key/abc"],
        ["kms:ScheduleKeyDeletion", "arn:aws:kms:ap-southeast-1:111122223333:key/abc"],
        ["logs:DeleteLogGroup", "arn:aws:logs:ap-southeast-1:111122223333:log-group:/aws/aws-zero-trust/dev/cloudtrail"],
        ["logs:DeleteLogStream", "arn:aws:logs:ap-southeast-1:111122223333:log-group:/aws/aws-zero-trust/dev/cloudtrail:log-stream:abc"],
        ["logs:DeleteLogGroup", "arn:aws:logs:ap-southeast-1:111122223333:log-group:/aws/aws-zero-trust/dev/vpc-flow-logs"],
        ["logs:PutRetentionPolicy", "arn:aws:logs:ap-southeast-1:111122223333:log-group:/aws/aws-zero-trust/dev/cloudtrail"],
        ["s3:DeleteBucket", "arn:aws:s3:::aws-zero-trust-audit-dev-111122223333-ap-southeast-1"],
        ["s3:DeleteObject", "arn:aws:s3:::aws-zero-trust-audit-dev-111122223333-ap-southeast-1/AWSLogs/1.json.gz"],
        ["s3:PutBucketPolicy", "arn:aws:s3:::aws-zero-trust-audit-dev-111122223333-ap-southeast-1"],
        ["s3:PutBucketVersioning", "arn:aws:s3:::aws-zero-trust-audit-dev-111122223333-ap-southeast-1"],
        ["s3:PutLifecycleConfiguration", "arn:aws:s3:::aws-zero-trust-audit-dev-111122223333-ap-southeast-1"],
        ["s3:PutObject", "arn:aws:s3:::aws-zero-trust-audit-dev-111122223333-ap-southeast-1/AWSLogs/1.json.gz"],
        ["securityhub:DisableSecurityHub", "*"],
      ] : join(" on ", c)
      if !anytrue([
        for s in data.aws_iam_policy_document.cicd_permissions_boundary.statement :
        s.effect == "Deny"
        && anytrue([for a in s.actions : can(regex("^${replace(a, "*", ".*")}$", c[0]))])
        && anytrue([for r in s.resources : can(regex("^${replace(r, "*", ".*")}$", c[1]))])
      ])
    ]) == ""
    error_message = "The boundary must refuse every change to audit logs and detection."
  }

  # The apply role still needs these for the remote state.
  assert {
    condition = alltrue([
      for c in [
        ["s3:GetObject", "arn:aws:s3:::aws-zero-trust-tfstate-111122223333-ap-southeast-1/state/dev/terraform.tfstate"],
        ["s3:PutObject", "arn:aws:s3:::aws-zero-trust-tfstate-111122223333-ap-southeast-1/state/dev/terraform.tfstate"],
        ["s3:DeleteObject", "arn:aws:s3:::aws-zero-trust-tfstate-111122223333-ap-southeast-1/state/dev/terraform.tfstate"],
        ["s3:PutObject", "arn:aws:s3:::aws-zero-trust-tfstate-111122223333-ap-southeast-1/state/dev/terraform.tfstate.tflock"],
        ["s3:DeleteObject", "arn:aws:s3:::aws-zero-trust-tfstate-111122223333-ap-southeast-1/state/dev/terraform.tfstate.tflock"],
      ] :
      toset([
        for s in data.aws_iam_policy_document.cicd_permissions_boundary.statement : s.effect
        if anytrue([for a in s.actions : can(regex("^${replace(a, "*", ".*")}$", c[0]))])
        && anytrue([for r in s.resources : can(regex("^${replace(r, "*", ".*")}$", c[1]))])
      ]) == toset(["Allow"])
    ])
    error_message = "The boundary must allow access to the remote state and its lock."
  }
}
