# Set up everything

This creates the state storage, the CI roles with a budget, and a network with an audit trail, in one AWS account. Use a test account the first time. The [README](../README.md#set-up-everything) says what each part costs.

You need:

- [Terraform](https://developer.hashicorp.com/terraform/install) 1.10 or newer (tested with 1.17.3), Bash and `make`
- The [AWS CLI](https://docs.aws.amazon.com/cli/latest/userguide/getting-started-install.html), signed in as an administrator with a short session, for example through IAM Identity Center. Don't create access keys for the root user.
- Your own copy (fork) of this repository, if its workflows should use the CI roles

Run all commands from the root of the repository. Terraform shows a plan before it changes anything; read it before you continue.

## 1. State storage, once

```bash
terraform -chdir=bootstrap init
terraform -chdir=bootstrap plan -out=bootstrap.tfplan
terraform -chdir=bootstrap apply bootstrap.tfplan
terraform -chdir=bootstrap output -raw backend_hcl > bootstrap.backend.hcl
```

This part cannot keep its own state in the bucket that it creates. Keep `bootstrap/terraform.tfstate` in a safe place, or you have to import the resources later. Git ignores it and `bootstrap.backend.hcl`.

## 2. CI roles and budget

```bash
cp live/foundation/terraform.tfvars.example live/foundation/terraform.tfvars
```

Edit the new file:

- `github_org` and `github_repo`: your own repository. Its workflows get access to your account.
- `github_owner_id` and `github_repository_id`: also needed if the repository was created after July 15, 2026. The file has the command that shows them.
- `alert_email_addresses`: who hears about costs. AWS sends each new address an email with a link. Open it within 12 hours, signed in to the account, or no alerts arrive.
- `state_plan_policy_arn` and `state_access_policy_arn`: only needed if CI should use the state. `terraform -chdir=bootstrap output` shows both.
- `create_oidc_provider`: `false` if the account already has a provider for GitHub, because there can be only one. Then set `existing_oidc_provider_arn` too.

Then:

```bash
make plan-foundation    # trusted_subjects must name your repository
make apply-foundation
```

To check that GitHub can sign in, run the workflow **AWS OIDC Verify** in your repository. In a fork, first allow workflows on its **Actions** page.

```bash
gh secret set AWS_PLAN_ROLE_ARN --body "$(terraform -chdir=live/foundation output -raw plan_role_arn)"
gh variable set AWS_REGION --body "ap-south-1"
gh workflow run aws-oidc-verify.yml
```

## 3. Network and audit trail

```bash
cp live/dev/terraform.tfvars.example live/dev/terraform.tfvars
make plan-dev
make apply-dev
```

If your account already uses GuardDuty, Security Hub or AWS Config in this region, set `enable_security_baseline = false`, because AWS allows each of them only once per region.

In another region, also change `availability_zone_names`.

To get an email when somebody changes something dangerous, set `alert_email_addresses`. Each address has to [confirm it](../modules/account-alerts/README.md#1-confirm-each-address) first.

## Remove it again

```bash
make destroy-dev
```

This removes part 3 without asking, **including the recorded logs,** and fails if something is left. The encryption key stays for another seven days, in case you need it back.

Parts 1 and 2 cost almost nothing and can stay. If you want them gone, remove part 2 first, and empty the bucket of part 1 before you remove it, with all old versions:

```bash
terraform -chdir=live/foundation destroy
terraform -chdir=bootstrap destroy
```

After that, nobody can sign in from GitHub any more, and the budget alerts stop.
