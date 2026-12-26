# Checks that the CI roles trust the repository of the user. Runs without an AWS account.

provider "aws" {
  region                      = "ap-south-1"
  access_key                  = "test"
  secret_key                  = "test"
  skip_credentials_validation = true
  skip_metadata_api_check     = true
  skip_requesting_account_id  = true
}

override_data {
  target = module.iam_oidc.data.aws_caller_identity.current
  values = { account_id = "111122223333" }
}

variables {
  github_org            = "octo-org"
  github_repo           = "octo-repo"
  alert_email_addresses = ["alerts@example.com"]
}

run "trusts_the_given_repository" {
  command = plan

  assert {
    condition     = output.trusted_subjects.plan == "repo:octo-org/octo-repo:*"
    error_message = "The plan role must trust the given repository, not ${output.trusted_subjects.plan}."
  }

  assert {
    condition     = output.trusted_subjects.apply == "repo:octo-org/octo-repo:ref:refs/heads/main"
    error_message = "The apply role must trust the main branch of the given repository, not ${output.trusted_subjects.apply}."
  }
}
