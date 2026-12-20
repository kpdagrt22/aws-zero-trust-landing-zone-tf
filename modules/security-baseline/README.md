# `security-baseline` Terraform Module

Reusable security baseline bundling a shared hardened audit S3 bucket, multi-region CloudTrail, GuardDuty, AWS Config, and Security Hub with CIS AWS Foundations Benchmark v3.0.0 and AWS Foundational Security Best Practices v1.0.0.

## Inputs

| Name | Type | Default | Description |
| --- | --- | --- | --- |
| `environment` | `string` | `"dev"` | Environment label used in resource and audit bucket names. Limited to 2–12 lowercase characters so `aws-zero-trust-audit-<environment>-<account>-<region>` fits S3's 63-character limit. |
| `kms_key_arn` | `string` | required | KMS CMK ARN used for CloudTrail, the CloudTrail CloudWatch log group, and the audit S3 bucket. |
| `force_destroy_log_buckets` | `bool` | `false` | Allow Terraform to delete the audit bucket when it still contains logs. Set `true` only in ephemeral stacks. |
| `enable_cloudtrail` | `bool` | `true` | Create the multi-region trail. |
| `enable_guardduty` | `bool` | `true` | Enable the GuardDuty detector. |
| `enable_config` | `bool` | `true` | Enable AWS Config recorder, delivery channel, and IAM role. |
| `enable_security_hub` | `bool` | `true` | Enable Security Hub and subscribe to CIS v3.0.0 and FSBP v1.0.0. |
| `log_retention_days` | `number` | `7` | CloudWatch Logs retention for CloudTrail logs; S3 noncurrent versions expire after 90 days. |
| `tags` | `map(string)` | `{}` | Additional tags applied to resources. |

## Outputs

| Name | Description |
| --- | --- |
| `audit_bucket_name` | Name of the hardened audit S3 bucket. |
| `audit_bucket_arn` | ARN of the hardened audit S3 bucket. |
| `cloudtrail_arn` | Trail ARN, or `null` when CloudTrail is disabled. |
| `guardduty_detector_id` | Detector ID, or `null` when GuardDuty is disabled. |
| `config_recorder_name` | Config recorder name, or `null` when Config is disabled. |
| `security_hub_arn` | Security Hub account ARN, or `null` when Security Hub is disabled. |

## Behavior

- **Audit bucket:** `aws-zero-trust-audit-<environment>-<account>-<region>` stays inside the `aws-zero-trust-*` prefix permitted by the IAM permissions boundary. It uses `BucketOwnerEnforced`, versioning, all four public-access blocks, SSE-KMS with a bucket key, lifecycle cleanup (`abort_incomplete_multipart_upload` 7 days, noncurrent versions 90 days, each with explicit `filter {}`), and a TLS-only bucket policy. CloudTrail writes under `cloudtrail/AWSLogs/<account>/*`; Config writes under `config/AWSLogs/<account>/Config/*`.
- **CloudTrail:** multi-region trail with global service events, log-file validation, KMS encryption, management event logging, and CloudWatch Logs delivery via a dedicated role scoped to the trail's log group. Explicit `depends_on` waits for the bucket policy and role policy before trail creation.
- **GuardDuty:** detector enabled with `finding_publishing_frequency = "SIX_HOURS"`.
- **AWS Config:** dedicated role with the partition-aware `AWS_ConfigRole` managed policy (`arn:<partition>:iam::aws:policy/service-role/AWS_ConfigRole`, not `AWSConfigRoleForOrganizations`) plus an inline policy scoped to `s3:GetBucketAcl`, `s3:ListBucket`, and `s3:PutObject` under the Config prefix. Delivery channel depends on the bucket policy and Config role policy.
- **Security Hub:** account configured with `control_finding_generator = "SECURITY_CONTROL"` and `auto_enable_controls = true`; explicit subscriptions:
  - CIS AWS Foundations Benchmark v3.0.0: `arn:<partition>:securityhub:<region>::standards/cis-aws-foundations-benchmark/v/3.0.0`
  - AWS Foundational Security Best Practices v1.0.0: `arn:<partition>:securityhub:<region>::standards/aws-foundational-security-best-practices/v/1.0.0`

## Checkov Exemptions

| Resource | Check | Reason |
| --- | --- | --- |
| Audit S3 bucket | `CKV_AWS_18` | Avoids a second cost-bearing access-log bucket in the ephemeral lab; CloudTrail and Config deliver audit data here. |
| Audit S3 bucket | `CKV_AWS_144` | Single-region ephemeral lab omits replication; versioning is enabled. |
| Audit S3 bucket | `CKV2_AWS_62` | Avoids an extra event pipeline in the lab; GuardDuty, Security Hub, and CloudWatch Logs are the detection path. |
| CloudTrail log group | `CKV_AWS_338` | Lab retention defaults to 7 days to cap logging cost; production should use at least 365 days. |
| CloudTrail trail | `CKV_AWS_252` | SNS log-file notifications are outside the ephemeral lab scope; production should add an SNS topic and subscription. |
| GuardDuty detector | `CKV2_AWS_3` | Single-account ephemeral lab does not configure an AWS Organizations GuardDuty delegated administrator; org-wide auto-enable is part of the multi-account production upgrade path. |

## Ephemeral Teardown Safety

`force_destroy_log_buckets` defaults to `false` in this reusable module. `live/dev` sets it to `true` so `make destroy-dev` can delete the non-empty CloudTrail/Config audit bucket instead of hanging. Persistent stacks should keep it `false`.

## Usage

```hcl
module "security_baseline" {
  source = "../../modules/security-baseline"

  environment               = "dev"
  kms_key_arn               = module.kms.key_arn
  force_destroy_log_buckets = true
  log_retention_days        = 7
  tags = {
    Project = "aws-zero-trust-landing-zone-tf"
  }
}
```
