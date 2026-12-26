# `iam-oidc` Terraform Module

Reusable module that creates a GitHub Actions OIDC provider (or reuses an existing one), split least-privilege plan and apply IAM roles, and a shared CI/CD permissions boundary. No IAM users or static access keys are created.

## Inputs

| Name | Type | Default | Description |
| --- | --- | --- | --- |
| `github_org` | `string` | required | GitHub organization or user owning the repository. |
| `github_repo` | `string` | required | GitHub repository allowed to assume the roles. |
| `github_owner_id` | `string` | `null` | Immutable GitHub owner ID for OIDC `sub` claims on repositories created after July 15, 2026. Set together with `github_repository_id`. |
| `github_repository_id` | `string` | `null` | Immutable GitHub repository ID for OIDC `sub` claims on repositories created after July 15, 2026. Set together with `github_owner_id`. |
| `allowed_apply_branch` | `string` | `"main"` | Branch whose runs may assume the apply role (exact `StringEquals` match). |
| `create_oidc_provider` | `bool` | `true` | Create the GitHub Actions OIDC provider. |
| `existing_oidc_provider_arn` | `string` | `null` | Existing provider ARN; required when `create_oidc_provider = false`. |
| `state_access_policy_arn` | `string` | `null` | Optional bootstrap policy that may read and write the state. Attached to the apply role only. |
| `state_plan_policy_arn` | `string` | `null` | Optional bootstrap policy that may read the state and take the lock. Attached to the plan role. |
| `max_session_duration` | `number` | `3600` | Maximum session duration in seconds (`3600`–`43200`). |
| `permissions_boundary_name` | `string` | `"github-actions-tf-permissions-boundary"` | Name of the shared permissions boundary policy. |
| `plan_role_name` | `string` | `"github-actions-tf-plan"` | Name of the read-only plan role. |
| `apply_role_name` | `string` | `"github-actions-tf-apply"` | Name of the branch-restricted apply role. |
| `tags` | `map(string)` | `{}` | Additional tags applied to module resources. |

## Outputs

| Name | Description |
| --- | --- |
| `oidc_provider_arn` | ARN of the GitHub Actions OIDC provider in use. |
| `plan_role_arn` | ARN of the read-only plan role. |
| `plan_role_name` | Name of the read-only plan role. |
| `apply_role_arn` | ARN of the branch-restricted apply role. |
| `apply_role_name` | Name of the branch-restricted apply role. |
| `trusted_subjects` | Which GitHub workflows may use the `plan` and the `apply` role. |
| `permissions_boundary_arn` | ARN of the shared CI/CD permissions boundary. |

## Trust Policy Claims

| Role | Claim | Operator | Value | Purpose |
| --- | --- | --- | --- | --- |
| `plan` | `token.actions.githubusercontent.com:aud` | `StringEquals` | `sts.amazonaws.com` | Restricts tokens to AWS STS audience. |
| `plan` | `token.actions.githubusercontent.com:sub` | `StringLike` | `repo:<org>/<repo>:*` | Allows pull-request plan runs only from the configured repository. |
| `apply` | `token.actions.githubusercontent.com:aud` | `StringEquals` | `sts.amazonaws.com` | Restricts tokens to AWS STS audience. |
| `apply` | `token.actions.githubusercontent.com:sub` | `StringEquals` | `repo:<org>/<repo>:ref:refs/heads/<allowed_apply_branch>` | Allows apply only from the exact branch, never a wildcard. |

`thumbprint_list` is intentionally omitted: in `hashicorp/aws` `6.75.0` it is optional and computed, and AWS natively trusts GitHub Actions' root CA.

For repositories created after July 15, 2026, GitHub's default `sub` claim includes immutable IDs (`repo:<owner>@<owner-id>/<repo>@<repo-id>:...`). Set both `github_owner_id` and `github_repository_id` for those repositories so the plan subject becomes `repo:<owner>@<owner-id>/<repo>@<repo-id>:*` and the apply subject becomes `repo:<owner>@<owner-id>/<repo>@<repo-id>:ref:refs/heads/<allowed_apply_branch>`. Leave both null for legacy name-based subjects.

## Permissions Boundary

`aws_iam_policy.cicd_permissions_boundary` is attached to both roles and caps what their identity policies can do:

- Explicit `Allow` lists only (no `Action: "*"`) for scoped S3 (`aws-zero-trust-*`), DynamoDB (`aws-zero-trust-*`), KMS, EC2/VPC, CloudTrail (`aws-zero-trust-*`), CloudWatch Logs (`/aws/aws-zero-trust/*`), GuardDuty, Security Hub, SNS (`aws-zero-trust-*`), AWS Budgets, AWS Config, IAM read-only, and `sts:GetCallerIdentity`.
- Account-level regional actions are gated with `aws:RequestedRegion`; global/account-level actions (Budgets, IAM read-only, STS) are gated with `aws:PrincipalAccount` because global services route to `us-east-1`.
- Explicit `Deny` guardrails block account/billing/organization takeover, static IAM user/access-key creation, and disabling/deleting CloudTrail, GuardDuty, Security Hub, or KMS keys.
- CI also cannot change what is recorded or delete the records: trail settings, the AWS Config recorder and delivery channel, KMS key policies, log groups and their retention, and the audit bucket (`aws-zero-trust-audit-*`) with its objects.
- CI cannot plan or apply `live/dev`. The boundary leaves out actions that stack needs, such as `ec2:DescribeAvailabilityZones` and `iam:CreateRole`. An admin applies it from a workstation.
- The policy uses `minified_json` to remain within the IAM managed policy size quota.

The plan role attaches AWS-managed `ReadOnlyAccess`, narrowed by the boundary. The apply role has no general permissions policy by default; attach workload/infrastructure policies from `live/` stacks as they are added.

## Usage

```hcl
module "iam_oidc" {
  source = "../../modules/iam-oidc"

  github_org                 = "your-org"
  github_repo                = "your-repo"
  allowed_apply_branch       = "main"
  create_oidc_provider       = true
  state_access_policy_arn    = "<bootstrap state_access_policy_arn output>"
  state_plan_policy_arn      = "<bootstrap state_plan_policy_arn output>"
  max_session_duration       = 3600
  permissions_boundary_name  = "github-actions-tf-permissions-boundary"
  plan_role_name             = "github-actions-tf-plan"
  apply_role_name            = "github-actions-tf-apply"
  tags = {
    Project     = "aws-zero-trust-landing-zone-tf"
    ManagedBy   = "terraform"
    CostCenter  = "portfolio-lab"
  }
}
```

Set the repository secret `AWS_PLAN_ROLE_ARN` (from `plan_role_arn`), and optionally the variable `AWS_REGION` (`ap-south-1` by default), to run the manual `AWS OIDC Verify` workflow. To reuse an existing provider instead of creating one, set `create_oidc_provider = false` and provide `existing_oidc_provider_arn`.
