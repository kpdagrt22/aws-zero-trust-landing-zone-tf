# Changelog

## 0.2.0

Emails about dangerous changes in your account, and modules that fit into your own Terraform.

**Before you upgrade a setup from 0.1.0:**

- **You use `bootstrap`?** The lock of the state moves from DynamoDB to a file in S3. [Move it step by step](https://github.com/kpdagrt22/aws-zero-trust-landing-zone-tf/blob/v0.2.0/bootstrap/README.md#move-from-the-dynamodb-table). Without `lock_table_name`, the next apply deletes the table that you still use. The outputs `dynamodb_table_name` and `dynamodb_table_arn` are gone.
- **You use the workflow "AWS OIDC Verify"?** It takes `AWS_PLAN_ROLE_ARN` from a secret now, not from a variable: `gh secret set AWS_PLAN_ROLE_ARN`.
- Leave `name_prefix` as it is. Another value replaces resources, for example the audit bucket.

**New**

- **[`account-alerts`](https://github.com/kpdagrt22/aws-zero-trust-landing-zone-tf/blob/v0.2.0/modules/account-alerts/README.md):** an email when somebody uses the root user, stops CloudTrail, or changes access, keys, buckets or the alerts themselves. Each one says what to do.
- **`iam-oidc` can use your own limit for the CI roles,** with `create_permissions_boundary = false` and `permissions_boundary_arn`. Until now, the roles could only do what this project needs.
- **Your own names:** `name_prefix` in `iam-oidc`, `kms`, `vpc` and `security-baseline` replaces `aws-zero-trust` in all names. Choose it before the first apply.
- **Each module has an example that you can copy.** CI tries all of them.

**Better**

- **No account number in public logs.** The log of the workflow "AWS OIDC Verify" showed the number of your AWS account, and in a public repository, everybody can read it.
- **One thing less to pay for and to protect:** Terraform locks the state without a DynamoDB table.

It is still a tested lab project. CI checks it without an AWS account, and in a real one, only the sign-in from GitHub was tried so far. Nobody outside has reviewed it. Read the [limits](https://github.com/kpdagrt22/aws-zero-trust-landing-zone-tf/blob/v0.2.0/README.md#limits), and try it in a test account first.

## 0.1.0

The first release. Use single modules from your own Terraform, or set up a whole test account.

It is a tested lab project. CI checks it without an AWS account. In a real one, only the sign-in from GitHub was tried so far, with an older version of `iam-oidc`. Nobody outside has reviewed it. Read the [limits](https://github.com/kpdagrt22/aws-zero-trust-landing-zone-tf/blob/v0.1.0/README.md#limits), and try it in a test account first.

### Two things that work alone

- **[`github-roles`](https://github.com/kpdagrt22/aws-zero-trust-landing-zone-tf/blob/v0.1.0/tools/github-roles/README.md)** shows which GitHub workflows can use your AWS roles, what is risky about that, and how to fix it. One file, only reads.
- **[`iam-oidc`](https://github.com/kpdagrt22/aws-zero-trust-landing-zone-tf/blob/v0.1.0/modules/iam-oidc/README.md)** lets your GitHub workflows sign in to AWS without stored keys. Only your repository can use the roles, and the one that makes changes only from `main`.

```hcl
module "github" {
  source = "github.com/kpdagrt22/aws-zero-trust-landing-zone-tf//modules/iam-oidc?ref=v0.1.0"

  github_org  = "your-org"
  github_repo = "your-repo"
}
```

If the repository was created after July 15, 2026, the module also needs two numbers. [The README](https://github.com/kpdagrt22/aws-zero-trust-landing-zone-tf/blob/v0.1.0/README.md#start-with-one-module) shows how to get them.

### The other modules

- [`audit-archive`](https://github.com/kpdagrt22/aws-zero-trust-landing-zone-tf/blob/v0.1.0/modules/audit-archive/README.md) keeps audit records that nobody can change or delete
- [`security-baseline`](https://github.com/kpdagrt22/aws-zero-trust-landing-zone-tf/blob/v0.1.0/modules/security-baseline/README.md) turns on CloudTrail, GuardDuty, AWS Config and Security Hub
- [`vpc`](https://github.com/kpdagrt22/aws-zero-trust-landing-zone-tf/blob/v0.1.0/modules/vpc/README.md) is a network without a way to the internet
- [`budgets`](https://github.com/kpdagrt22/aws-zero-trust-landing-zone-tf/blob/v0.1.0/modules/budgets/README.md) sends emails at fixed parts of a monthly limit
- [`kms`](https://github.com/kpdagrt22/aws-zero-trust-landing-zone-tf/blob/v0.1.0/modules/kms/README.md) creates an encryption key for the others

[Set up everything](https://github.com/kpdagrt22/aws-zero-trust-landing-zone-tf/blob/v0.1.0/docs/setup.md) has the commands for a whole account, and says what it costs.

### What you need

Terraform 1.10 or newer, and the AWS provider 6.75 or newer, but not 7.
