# Checks which role gets which state policy. Runs without an AWS account.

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

variables {
  github_org                 = "octo-org"
  github_repo                = "octo-repo"
  create_oidc_provider       = false
  existing_oidc_provider_arn = "arn:aws:iam::111122223333:oidc-provider/token.actions.githubusercontent.com"
  state_access_policy_arn    = "arn:aws:iam::111122223333:policy/state-access"
  state_plan_policy_arn      = "arn:aws:iam::111122223333:policy/state-plan"
}

run "each_role_gets_its_own_policy" {
  command = plan

  assert {
    condition     = aws_iam_role_policy_attachment.plan_state_access[0].policy_arn == var.state_plan_policy_arn
    error_message = "The plan role must get the read-only state policy."
  }

  assert {
    condition     = aws_iam_role_policy_attachment.apply_state_access[0].policy_arn == var.state_access_policy_arn
    error_message = "The apply role must get the read-write state policy."
  }
}

run "plan_role_gets_no_write_policy_by_default" {
  command = plan

  variables {
    state_plan_policy_arn = null
  }

  assert {
    condition     = length(aws_iam_role_policy_attachment.plan_state_access) == 0
    error_message = "Without its own policy, the plan role must not get the policy of the apply role."
  }
}

run "same_policy_for_both_roles_is_refused" {
  command = plan

  variables {
    state_plan_policy_arn = var.state_access_policy_arn
  }

  expect_failures = [var.state_plan_policy_arn]
}
