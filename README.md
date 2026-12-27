# AWS Zero-Trust Landing Zone

**A safe start for one AWS account, in Terraform: GitHub Actions without stored keys, a record of what happens, and private subnets without a way to the internet.**

[![Security and Lint](https://github.com/kpdagrt22/aws-zero-trust-landing-zone-tf/actions/workflows/security-and-lint.yml/badge.svg?branch=main)](https://github.com/kpdagrt22/aws-zero-trust-landing-zone-tf/actions/workflows/security-and-lint.yml)
[![License](https://img.shields.io/badge/license-Apache--2.0-blue.svg)](LICENSE)

| You want to | What you get |
| --- | --- |
| Let GitHub Actions use AWS without stored keys | [`iam-oidc`](modules/iam-oidc/README.md): one role that can only read, for any workflow of your repository, and one for changes, only from `main` |
| Find roles that let strangers in | [`github-roles`](tools/github-roles/README.md): one command that lists who on GitHub can use each role of your account, and how to fix it. It works without the rest. |
| Keep CI away from your audit trail | A limit on both roles: they cannot switch off CloudTrail, GuardDuty, AWS Config or Security Hub, or delete what was recorded |
| Store the Terraform state safely | [`bootstrap`](bootstrap/README.md): an encrypted bucket with old versions and a lock. The read-only role cannot change the state. |
| Keep evidence that nobody can delete | [`audit-archive`](modules/audit-archive/README.md): a locked bucket, one role that can only add records, and one that can only read them |
| Hear about a growing bill | [`budgets`](modules/budgets/README.md): emails at fixed parts of a monthly limit |
| Record and check what happens in the account | [`security-baseline`](modules/security-baseline/README.md): CloudTrail, GuardDuty, AWS Config and Security Hub |
| Hear about dangerous changes | [`account-alerts`](modules/account-alerts/README.md): an email when somebody uses the root user, stops CloudTrail, or changes access, keys or buckets, and what to do then |
| Run workloads without a way to the internet | [`vpc`](modules/vpc/README.md): private subnets that reach S3, STS and ECR directly, and a log of all connections |

> **Status: a tested lab project.** No part of it has run in a customer's AWS account, and CI never creates anything in AWS. Nobody outside has reviewed it. Read the [limits](#limits), and try it in a test account first.

It is made for **one account**. For many accounts with central rules, look at [AWS Control Tower](https://docs.aws.amazon.com/controltower/latest/userguide/what-is-control-tower.html) instead.

## Start with one module

The best one to start with is `iam-oidc`, because it replaces access keys in GitHub, and those are easy to leak. It costs nothing. In your own Terraform:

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

# What the role for changes can do. The other one can only read.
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

Before you apply, check in the plan that `trusted_subjects` names your repository. The [changelog](CHANGELOG.md) says what changes between releases.

A workflow then signs in like this:

```yaml
permissions:
  contents: read
  id-token: write

steps:
  - uses: aws-actions/configure-aws-credentials@v6
    with:
      role-to-assume: arn:aws:iam::<account>:role/github-actions-tf-plan # plan_role_arn
      aws-region: <region>
```

**The limit counts, whatever policies the roles get.** `PowerUserAccess` allows everything except managing users, roles and their rights. So somebody who gets into your workflow cannot make themselves an administrator.

It is too narrow if your Terraform creates roles or gives them to a service, as most Lambda functions need. Then write a policy of your own, and use its ARN.

**The other role can be used from every branch,** and it can also read data, such as files in S3. If not everybody who may push a branch should see that, [forbid it](modules/iam-oidc/README.md#use-it).

Every other module has such an example in its README. CI tries them all from an empty folder.

## Set up everything

There are three parts. [Set up everything](docs/setup.md) has the commands, and says how to remove it all again.

```mermaid
flowchart LR
  B["1. bootstrap<br/>once"] --> F["2. live/foundation<br/>stays"]
  B --> D["3. live/dev<br/>remove it after use"]
  F --> R["CI roles<br/>and budget"]
  D --> K["Key"]
  K --> N["Network"]
  K --> S["CloudTrail, GuardDuty,<br/>Config, Security Hub"]
```

| Part | What it costs in Mumbai (`ap-south-1`), the default region |
| --- | --- |
| 1. State | Cents per month |
| 2. CI roles and budget | Nothing |
| 3. Encryption key | $1 a month |
| 3. Private access to STS and ECR in two zones | $0.078 an hour, or about $57 a month. Without it: `enable_interface_endpoints = false`. |
| 3. CloudTrail, GuardDuty, Config, Security Hub and logs | Depends on use, for example $0.003 for each change that Config records and $0.001 for each check of Security Hub |

These are AWS list prices of December 2026, without tax.

You run all of this from your own computer. No workflow in this repository changes anything in AWS.

## What is tested

| Test | What it shows |
| --- | --- |
| `terraform test` for [`iam-oidc`](modules/iam-oidc/tests) and [`live/foundation`](live/foundation/tests) | Only your repository can use the roles, and the one that makes changes only from `main`. The limit refuses 24 ways to stop or delete the records. |
| [Unit tests](tools/github-roles/tests) of `github-roles` | It knows 21 ways to write a trust policy, and says who gets in |
| `terraform test` for [`audit-archive`](modules/audit-archive/tests) | Each record is locked, the writer can only add and the reader can only read. Everybody else is refused, also administrators. |
| [60 sample events](modules/account-alerts/tests/events/samples.py) for `account-alerts` | Each of 44 dangerous changes raises the right alert, and 16 normal ones raise none, according to the matcher that AWS uses itself |
| `terraform test` for [`bootstrap`](bootstrap/tests) | The read-only role can lock the state, but not change it |
| `terraform validate`, TFLint and Checkov | Every module is valid, and has no known misconfiguration except those with a reason next to them |

You can run the tests without an AWS account. With [Terraform](https://developer.hashicorp.com/terraform/install) 1.10 or newer:

```bash
git clone https://github.com/kpdagrt22/aws-zero-trust-landing-zone-tf.git
cd aws-zero-trust-landing-zone-tf/modules/iam-oidc
terraform init -backend=false
terraform test
```

**Not tested:** almost everything that needs AWS. That includes removing the resources, and whether logs, findings, alerts and budget emails arrive. Only the sign-in from GitHub was tried in a real account: it worked on 21 December 2026, with an older version of `iam-oidc`. The modules `kms`, `vpc`, `security-baseline` and `budgets` have no tests of their own yet.

## Limits

- **A budget warns you, but does not stop anything.** AWS updates the numbers behind it only a few times a day, so an email can come hours late.
- **An administrator can delete the records of CloudTrail and Config.** Their bucket is in the same account, and `live/dev` deletes it together with everything else. The module [`audit-archive`](modules/audit-archive/README.md) keeps records that nobody can delete, but `live/dev` does not use it yet.
- **Nobody gets a message** when Security Hub finds something, or GuardDuty something with a severity below 7. [`account-alerts`](modules/account-alerts/README.md) only reports serious threats and dangerous changes, and `live/dev` only uses it if you set `alert_email_addresses`.
- **CI cannot create `live/dev`,** on purpose. An administrator does that with a short session.
- **The names in `live/dev` and `live/foundation` belong to this project.** The modules can use yours, with `name_prefix`.

## More

- Decisions: [GitHub sign-in instead of keys](docs/adr/ADR-001-github-oidc-vs-static-keys.md), [private access instead of a NAT gateway](docs/adr/ADR-002-vpc-endpoints-cost-security-tradeoff.md)
- [Which topics of the AWS Security and Terraform exams are in here](docs/certifications.md)

It belongs to three other projects that also work alone: a [gateway](https://github.com/kpdagrt22/mcp-oauth21-security-gateway) that decides which tools an AI agent may call, [policies and sandboxes](https://github.com/kpdagrt22/k8s-runtime-supplychain-hardening) for Kubernetes, and an [EKS platform](https://github.com/kpdagrt22/eks-gitops-platform-blueprint) to run both on.

Found a mistake, or does it not work in your account? [Open an issue](https://github.com/kpdagrt22/aws-zero-trust-landing-zone-tf/issues/new/choose). For your own changes, see [CONTRIBUTING.md](CONTRIBUTING.md), and for security problems [SECURITY.md](SECURITY.md).

[Apache License 2.0](LICENSE)
