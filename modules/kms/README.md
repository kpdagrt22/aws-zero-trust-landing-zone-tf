# `kms` Terraform Module

Reusable KMS customer-managed key with annual rotation, a lab-friendly deletion window, and a confused-deputy-safe key policy that CloudWatch Logs, CloudTrail, and AWS Config can reuse.

## Use it

```hcl
module "kms" {
  source = "github.com/kpdagrt22/aws-zero-trust-landing-zone-tf//modules/kms?ref=main" # it will be in v0.2.0

  name_prefix             = "acme"
  environment             = "prod"
  deletion_window_in_days = 30
}
```

Other resources use the key with `module.kms.key_arn`. To encrypt something in S3 or SNS with it, for example, a role also needs the right to use it in its own IAM policy.

<!-- BEGIN_TF_DOCS -->
## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| deletion_window_in_days | Waiting period in days before a scheduled KMS key deletion completes. Lab-friendly minimum is 7 days. | `number` | `7` | no |
| environment | Environment label used in the name of the key, alias/<name_prefix>-<environment>-platform. | `string` | `"dev"` | no |
| name_prefix | Start of the names of all resources, for example the name of your company or project. If CI manages them with the roles of iam-oidc, use the same prefix there. | `string` | `"aws-zero-trust"` | no |
| tags | Additional tags applied to KMS resources. | `map(string)` | `{}` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| alias_arn | ARN of the platform KMS alias. |
| alias_name | Name of the platform KMS alias. |
| key_arn | ARN of the platform KMS customer-managed key. |
| key_id | ID of the platform KMS customer-managed key. |
<!-- END_TF_DOCS -->

## Key Policy

| Statement | Principal | Actions | Conditions |
| --- | --- | --- | --- |
| `AllowRootAccountAdministration` | Account root (`arn:<partition>:iam::<account>:root`) | `kms:*` | `StringEquals aws:PrincipalAccount = <account>` |
| `AllowCloudWatchLogs` | `logs.<region>.amazonaws.com` | Encrypt, Decrypt, ReEncryptFrom/To, GenerateDataKey, GenerateDataKeyWithoutPlaintext, DescribeKey | `ArnLike kms:EncryptionContext:aws:logs:arn = arn:<partition>:logs:<region>:<account>:log-group:*` |
| `AllowCloudTrailDescribeKey` | `cloudtrail.amazonaws.com` | `kms:DescribeKey` | `StringEquals aws:SourceAccount = <account>` (no encryption context) |
| `AllowCloudTrailEncryptLogs` | `cloudtrail.amazonaws.com` | `kms:GenerateDataKey`, `kms:GenerateDataKeyWithoutPlaintext` | `StringEquals aws:SourceAccount = <account>` and `StringLike kms:EncryptionContext:aws:cloudtrail:arn = arn:<partition>:cloudtrail:*:<account>:trail/*` |
| `AllowAwsConfig` | `config.amazonaws.com` | Encrypt, Decrypt, ReEncryptFrom/To, GenerateDataKey, GenerateDataKeyWithoutPlaintext, DescribeKey | `StringEquals aws:SourceAccount = <account>` |

- The CloudTrail permissions are split so `DescribeKey` works without an encryption context while data-key generation remains scoped to trails in this account across Regions (multi-region trail safe).
- The root administration statement keeps the key from being orphaned; its `aws:PrincipalAccount` condition is redundant with the root ARN but keeps static analysis clean.
- Key rotation is enabled with a 365-day period. The default 7-day deletion window is intended for ephemeral lab teardown; production stacks should use 30 days.
