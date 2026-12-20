# `kms` Terraform Module

Reusable KMS customer-managed key with annual rotation, a lab-friendly deletion window, and a confused-deputy-safe key policy that CloudWatch Logs, CloudTrail, and AWS Config can reuse.

## Inputs

| Name | Type | Default | Description |
| --- | --- | --- | --- |
| `environment` | `string` | `"dev"` | Environment label used in `alias/aws-zero-trust-<environment>-platform`. |
| `deletion_window_in_days` | `number` | `7` | Pending-deletion window in days (`7`–`30`). |
| `tags` | `map(string)` | `{}` | Additional tags applied to KMS resources. |

## Outputs

| Name | Description |
| --- | --- |
| `key_id` | ID of the platform CMK. |
| `key_arn` | ARN of the platform CMK. |
| `alias_arn` | ARN of the platform KMS alias. |
| `alias_name` | Name of the platform KMS alias. |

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

## Usage

```hcl
module "kms" {
  source = "../../modules/kms"

  environment             = "dev"
  deletion_window_in_days = 7
  tags = {
    Project = "aws-zero-trust-landing-zone-tf"
  }
}
```
