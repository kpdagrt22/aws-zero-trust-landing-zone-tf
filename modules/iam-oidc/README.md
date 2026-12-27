# `iam-oidc` Terraform Module

Reusable module that creates a GitHub Actions OIDC provider (or reuses an existing one), split least-privilege plan and apply IAM roles, and a shared CI/CD permissions boundary. No IAM users or static access keys are created.

## Use it

```hcl
module "github" {
  source = "github.com/kpdagrt22/aws-zero-trust-landing-zone-tf//modules/iam-oidc?ref=main" # it will be in v0.2.0

  github_org  = "your-org"
  github_repo = "your-repo"

  # Also needed if the repository was created after July 15, 2026. To see the numbers:
  #   gh api repos/your-org/your-repo --jq '.owner.id, .id'
  # github_owner_id      = "<first number>"
  # github_repository_id = "<second number>"

  # What both roles can do at most.
  create_permissions_boundary = false
  permissions_boundary_arn    = "arn:aws:iam::aws:policy/PowerUserAccess"
}

# The role for plans can only read, but also data. This hides the data.
resource "aws_iam_role_policy" "plan_without_data" {
  name = "no-data"
  role = module.github.plan_role_name

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Deny"
      Action = [
        "dynamodb:BatchGetItem", "dynamodb:GetItem", "dynamodb:PartiQLSelect", "dynamodb:Query", "dynamodb:Scan",
        "logs:FilterLogEvents", "logs:GetLogEvents", "logs:StartLiveTail", "logs:StartQuery",
        "s3:GetObject*", "sqs:ReceiveMessage", "ssm:GetParameter*",
      ]
      NotResource = ["arn:aws:s3:::your-state-bucket/*"]
    }]
  })
}

# What the role for changes can do.
resource "aws_iam_role_policy_attachment" "apply" {
  role       = module.github.apply_role_name
  policy_arn = "arn:aws:iam::aws:policy/AmazonS3FullAccess"
}

output "plan_role_arn" {
  value = module.github.plan_role_arn
}

output "trusted_subjects" {
  value = module.github.trusted_subjects
}
```

Before you apply, check in the plan that `trusted_subjects` names your repository. The [main README](../../README.md#start-with-one-module) shows how a workflow signs in.

**The limit counts, whatever policies the roles get.** `PowerUserAccess` allows everything except managing users, roles and their rights. So somebody who gets into your workflow cannot make themselves an administrator.

It is too narrow if your Terraform creates roles or gives them to a service, as most Lambda functions need. Then write a policy of your own, and use its ARN.

**The other role can be used from every branch,** and it can also read data, such as files in S3. If not everybody who may push a branch should see that, keep `plan_without_data`. The list covers the usual places, not every service. Leave out what your Terraform manages itself, for example `ssm:GetParameter*` for parameters.

If your account knows GitHub already, set `create_oidc_provider = false` and `existing_oidc_provider_arn`. An account can have only one such provider.

<!-- BEGIN_TF_DOCS -->
## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| github_org | GitHub organization or user that owns the repository allowed to assume the OIDC roles. | `string` | n/a | yes |
| github_repo | GitHub repository name allowed to assume the OIDC roles. | `string` | n/a | yes |
| allowed_apply_branch | Git branch whose GitHub Actions runs may assume the apply role. Compared with StringEquals, never wildcards. | `string` | `"main"` | no |
| apply_role_name | Name of the Terraform apply role assumed only from the allowed GitHub branch. | `string` | `"github-actions-tf-apply"` | no |
| create_oidc_provider | Create the GitHub Actions OIDC provider. Set to false to reuse existing_oidc_provider_arn instead. | `bool` | `true` | no |
| create_permissions_boundary | Limit both roles to what this landing zone needs. Set to false for your own Terraform, and set permissions_boundary_arn instead. | `bool` | `true` | no |
| existing_oidc_provider_arn | ARN of an existing GitHub Actions OIDC provider. Required when create_oidc_provider is false. | `string` | `null` | no |
| github_owner_id | Immutable GitHub owner ID used in OIDC sub claims for repositories created after July 15, 2026. Set together with github_repository_id; leave both null for legacy name-based subjects. | `string` | `null` | no |
| github_repository_id | Immutable GitHub repository ID used in OIDC sub claims for repositories created after July 15, 2026. Set together with github_owner_id; leave both null for legacy name-based subjects. | `string` | `null` | no |
| max_session_duration | Maximum session duration in seconds for both OIDC roles. | `number` | `3600` | no |
| name_prefix | The limit lets both roles manage buckets, keys, trails, log groups and topics whose names start with this. Use the same prefix in the other modules. The name of the bucket with the Terraform state must start with it too. | `string` | `"aws-zero-trust"` | no |
| permissions_boundary_arn | ARN of the policy that limits both roles, whatever other policies they get. Required when create_permissions_boundary is false. | `string` | `null` | no |
| permissions_boundary_name | Name of the policy that limits both roles, if this module creates it. | `string` | `"github-actions-tf-permissions-boundary"` | no |
| plan_role_name | Name of the read-only Terraform plan role assumed by GitHub Actions pull requests. | `string` | `"github-actions-tf-plan"` | no |
| state_access_policy_arn | Optional ARN of the bootstrap policy that may read and write the remote state. Attached to the apply role only. | `string` | `null` | no |
| state_plan_policy_arn | Optional ARN of the bootstrap policy that may read the remote state and take the lock. Attached to the plan role. | `string` | `null` | no |
| tags | Additional tags applied to module resources. | `map(string)` | `{}` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| apply_role_arn | ARN of the Terraform apply role restricted to the allowed branch. |
| apply_role_name | Name of the Terraform apply role restricted to the allowed branch. |
| oidc_provider_arn | ARN of the GitHub Actions OIDC provider used by the roles. |
| permissions_boundary_arn | ARN of the permissions boundary attached to both OIDC roles. |
| plan_role_arn | ARN of the read-only Terraform plan role. |
| plan_role_name | Name of the read-only Terraform plan role. |
| trusted_subjects | Which GitHub workflows may use the plan and the apply role. Check that they name your own repository. |
<!-- END_TF_DOCS -->

## Trust Policy Claims

| Role | Claim | Operator | Value | Purpose |
| --- | --- | --- | --- | --- |
| `plan` | `token.actions.githubusercontent.com:aud` | `StringEquals` | `sts.amazonaws.com` | Restricts tokens to AWS STS audience. |
| `plan` | `token.actions.githubusercontent.com:sub` | `StringLike` | `repo:<org>/<repo>:*` | Allows pull-request plan runs only from the configured repository. |
| `apply` | `token.actions.githubusercontent.com:aud` | `StringEquals` | `sts.amazonaws.com` | Restricts tokens to AWS STS audience. |
| `apply` | `token.actions.githubusercontent.com:sub` | `StringEquals` | `repo:<org>/<repo>:ref:refs/heads/<allowed_apply_branch>` | Allows apply only from the exact branch, never a wildcard. |

`thumbprint_list` is intentionally omitted: in `hashicorp/aws` `6.75.0` it is optional and computed, and AWS natively trusts GitHub Actions' root CA.

For repositories created after July 15, 2026, GitHub's default `sub` claim includes immutable IDs (`repo:<owner>@<owner-id>/<repo>@<repo-id>:...`). Set both `github_owner_id` and `github_repository_id` for those repositories so the plan subject becomes `repo:<owner>@<owner-id>/<repo>@<repo-id>:*` and the apply subject becomes `repo:<owner>@<owner-id>/<repo>@<repo-id>:ref:refs/heads/<allowed_apply_branch>`. Leave both null for legacy name-based subjects.

## The limit for this landing zone

Without the two settings above, the module creates a limit of its own. It is made for the modules in this repository, and refuses everything else:

- Explicit `Allow` lists only (no `Action: "*"`) for scoped S3 (`<name_prefix>-*`), KMS, EC2/VPC, CloudTrail (`<name_prefix>-*`), CloudWatch Logs (`/aws/<name_prefix>/*`), GuardDuty, Security Hub, SNS (`<name_prefix>-*`), AWS Budgets, AWS Config, IAM read-only, and `sts:GetCallerIdentity`.
- Account-level regional actions are gated with `aws:RequestedRegion`; global/account-level actions (Budgets, IAM read-only, STS) are gated with `aws:PrincipalAccount` because global services route to `us-east-1`.
- Explicit `Deny` guardrails block account/billing/organization takeover, static IAM user/access-key creation, and disabling/deleting CloudTrail, GuardDuty, Security Hub, or KMS keys.
- CI also cannot change what is recorded or delete the records: trail settings, the AWS Config recorder and delivery channel, KMS key policies, log groups and their retention, and the audit bucket (`<name_prefix>-audit-*`) with its objects.
- CI cannot plan or apply `live/dev`. The boundary leaves out actions that stack needs, such as `ec2:DescribeAvailabilityZones` and `iam:CreateRole`. An admin applies it from a workstation.
- The policy uses `minified_json` to remain within the IAM managed policy size quota.

The plan role attaches AWS-managed `ReadOnlyAccess`, narrowed by the boundary. The apply role has no general permissions policy by default; attach workload/infrastructure policies from `live/` stacks as they are added.
