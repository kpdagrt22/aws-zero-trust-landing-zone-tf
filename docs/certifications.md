# Exam topics

For people who study for a certification and look for working examples.

## AWS Certified Security - Specialty (SCS-C03)

The domains are those of the [exam guide](https://docs.aws.amazon.com/aws-certification/latest/examguides/security-specialty-03.html).

| Domain | Where to look |
| --- | --- |
| Detection | [`security-baseline`](../modules/security-baseline/README.md): CloudTrail in all regions, GuardDuty, AWS Config, Security Hub. [`account-alerts`](../modules/account-alerts/README.md): emails about dangerous changes. [`vpc`](../modules/vpc/README.md): Flow Logs. |
| Incident Response | Logs in one encrypted bucket and in CloudWatch, with CloudTrail's check for changed files |
| Infrastructure Security | [`vpc`](../modules/vpc/README.md): private subnets, endpoints for S3, STS and ECR, an empty default security group |
| Identity and Access Management | [`iam-oidc`](../modules/iam-oidc/README.md): sign-in with GitHub's tokens, separate roles to read and to change, a permissions boundary |
| Data Protection | [`kms`](../modules/kms/README.md): a key with rotation, and a key policy that only lets the logging services of this account use it |
| Security Foundations and Governance | [`budgets`](../modules/budgets/README.md), [decision records](adr), and checks before each merge |

## HashiCorp Certified: Terraform Associate

| Topic | Where to look |
| --- | --- |
| Modules with checked inputs | [`modules`](../modules) |
| Remote state with a lock | [`bootstrap`](../bootstrap/README.md) |
| Tests | [`modules/iam-oidc/tests`](../modules/iam-oidc/tests) |
| Plan, apply and destroy | [Set up everything](setup.md) |
