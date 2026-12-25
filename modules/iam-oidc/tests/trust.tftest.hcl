# Checks who can assume the two CI roles. Runs without an AWS account.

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
}

run "only_this_repository" {
  command = plan

  assert {
    condition = jsondecode(aws_iam_role.plan.assume_role_policy).Statement == [{
      Sid       = "AllowGitHubActionsPlan"
      Effect    = "Allow"
      Action    = "sts:AssumeRoleWithWebIdentity"
      Principal = { Federated = var.existing_oidc_provider_arn }
      Condition = {
        StringEquals = { "token.actions.githubusercontent.com:aud" = "sts.amazonaws.com" }
        StringLike   = { "token.actions.githubusercontent.com:sub" = "repo:octo-org/octo-repo:*" }
      }
    }]
    error_message = "Only workflows of this repository may assume the plan role."
  }

  # StringEquals, so that a branch name with a wildcard cannot match more.
  assert {
    condition = jsondecode(aws_iam_role.apply.assume_role_policy).Statement == [{
      Sid       = "AllowGitHubActionsApplyFromAllowedBranch"
      Effect    = "Allow"
      Action    = "sts:AssumeRoleWithWebIdentity"
      Principal = { Federated = var.existing_oidc_provider_arn }
      Condition = {
        StringEquals = {
          "token.actions.githubusercontent.com:aud" = "sts.amazonaws.com"
          "token.actions.githubusercontent.com:sub" = "repo:octo-org/octo-repo:ref:refs/heads/main"
        }
      }
    }]
    error_message = "Only workflows on the main branch of this repository may assume the apply role."
  }
}

run "repository_ids" {
  command = plan

  variables {
    github_owner_id      = "1234"
    github_repository_id = "5678"
  }

  assert {
    condition = (
      jsondecode(aws_iam_role.plan.assume_role_policy).Statement[0].Condition.StringLike["token.actions.githubusercontent.com:sub"]
      == "repo:octo-org@1234/octo-repo@5678:*"
    )
    error_message = "With IDs, the plan role must trust the subject with IDs only."
  }

  assert {
    condition = (
      jsondecode(aws_iam_role.apply.assume_role_policy).Statement[0].Condition.StringEquals["token.actions.githubusercontent.com:sub"]
      == "repo:octo-org@1234/octo-repo@5678:ref:refs/heads/main"
    )
    error_message = "With IDs, the apply role must trust the subject with IDs only."
  }
}
