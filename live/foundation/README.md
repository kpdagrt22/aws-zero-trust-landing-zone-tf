# `live/foundation` — Persistent Control Plane

Near-zero-cost persistent stack that owns the GitHub Actions OIDC plan/apply roles, the CI permissions boundary, and the monthly AWS Cost budget. Ephemeral KMS/VPC resources live in `live/dev/`, not here.

## Remote State

This stack uses a partial S3 backend with fixed key `state/foundation/terraform.tfstate`. The bucket, Region, DynamoDB lock table, and encryption flag come from the git-ignored `bootstrap.backend.hcl` at the repository root.

```bash
# From the repository root, using outputs from the bootstrap stack:
terraform -chdir=bootstrap output -raw backend_hcl > bootstrap.backend.hcl
cp live/foundation/terraform.tfvars.example live/foundation/terraform.tfvars
# Edit live/foundation/terraform.tfvars: set your own github_org and github_repo, real alert_email_addresses,
# and optionally state_access_policy_arn and state_plan_policy_arn.
# If the repository was created after July 15, 2026, also set github_owner_id and github_repository_id,
# because GitHub then puts these numbers into its tokens.
```

`terraform.tfvars` is git-ignored. Replace the example alert address with a mailbox that somebody reads, and open the link that AWS sends there within 12 hours, signed in to the account. Without that, no alerts arrive.

## Plan and Apply

```bash
terraform -chdir=live/foundation init -backend-config=../../bootstrap.backend.hcl
terraform -chdir=live/foundation plan -out=foundation.tfplan
terraform -chdir=live/foundation apply foundation.tfplan
```

Or from the repository root:

```bash
make plan-foundation
make apply-foundation
```

Before you apply, look at `trusted_subjects` in the plan: it must name your repository, because its workflows get access to your AWS account.

The Makefile and teardown uses the existing `bootstrap.backend.hcl`; never commit that file or `terraform.tfvars`.

## Inputs

| Name | Default | Notes |
| --- | --- | --- |
| `aws_region` | `ap-south-1` | Region for the OIDC roles and budget. |
| `alert_email_addresses` | required | Budget notification recipients; no default. |
| `monthly_limit_usd` | `50` | Monthly cost limit; notifications at 20/50/100% actual and 80/100% forecasted. |
| `state_access_policy_arn` | `null` | Optional bootstrap `state_access_policy_arn` output for the apply role: read and write the state. |
| `state_plan_policy_arn` | `null` | Optional bootstrap `state_plan_policy_arn` output for the plan role: read the state and take the lock. |
| `github_org` | required | GitHub organization or user of the repository whose workflows may use the roles. |
| `github_repo` | required | Name of that repository. |
| `github_owner_id` | `null` | Immutable GitHub owner ID for OIDC `sub` claims; set with `github_repository_id` for repositories created after July 15, 2026. |
| `github_repository_id` | `null` | Immutable GitHub repository ID for OIDC `sub` claims; set with `github_owner_id`. |
| `create_oidc_provider` | `true` | Set false only when reusing an existing GitHub OIDC provider. |
| `existing_oidc_provider_arn` | `null` | Required when `create_oidc_provider = false`. |

## Outputs

- `oidc_provider_arn`
- `plan_role_arn`, `plan_role_name`
- `apply_role_arn`, `apply_role_name`
- `trusted_subjects`: which GitHub workflows may use the roles
- `permissions_boundary_arn`
- `budget_name`, `budget_arn`

## Post-Apply Wiring

Set the secret and the variable used by `.github/workflows/aws-oidc-verify.yml` (and future Terraform plan/apply workflows):

```bash
gh secret set AWS_PLAN_ROLE_ARN --body "$(terraform -chdir=live/foundation output -raw plan_role_arn)"
gh variable set AWS_REGION --body "ap-south-1"
```

Then run the manual **AWS OIDC Verify** workflow from GitHub Actions. It fails fast before AWS login if `AWS_PLAN_ROLE_ARN` is empty.

## Cost and Teardown

- Persistent cost is effectively $0: IAM OIDC provider, IAM roles/policy, and AWS Budgets have no direct charge. State storage/DynamoDB costs from `bootstrap/` are negligible.
- OIDC roles and the permissions boundary are persistent by design; destroying this stack removes CI access to AWS and the budget alerts.
- Do not run `terraform destroy` here unless you are intentionally retiring the foundation stack.
