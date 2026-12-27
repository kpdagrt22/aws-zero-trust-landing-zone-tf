# `security-baseline` Terraform Module

Reusable security baseline bundling a shared hardened audit S3 bucket, multi-region CloudTrail, GuardDuty, AWS Config, and Security Hub with CIS AWS Foundations Benchmark v3.0.0 and AWS Foundational Security Best Practices v1.0.0.

## Use it

```hcl
module "kms" {
  source = "github.com/kpdagrt22/aws-zero-trust-landing-zone-tf//modules/kms?ref=main" # it will be in v0.2.0

  name_prefix             = "acme"
  environment             = "prod"
  deletion_window_in_days = 30
}

module "security_baseline" {
  source = "github.com/kpdagrt22/aws-zero-trust-landing-zone-tf//modules/security-baseline?ref=main" # it will be in v0.2.0

  name_prefix        = "acme"
  environment        = "prod"
  kms_key_arn        = module.kms.key_arn
  log_retention_days = 365
}
```

**An account can have GuardDuty, Security Hub and the recorder of Config only once in each region.** If you use one of them already, switch it off here, for example with `enable_config = false`.

<!-- BEGIN_TF_DOCS -->
## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| kms_key_arn | ARN of the KMS customer-managed key used for CloudTrail, CloudWatch Logs, and the audit S3 bucket. | `string` | n/a | yes |
| enable_cloudtrail | Create the multi-region CloudTrail trail with log-file validation, KMS encryption, and CloudWatch Logs delivery. | `bool` | `true` | no |
| enable_config | Enable AWS Config recorder, delivery channel, recorder status, and dedicated IAM role. | `bool` | `true` | no |
| enable_guardduty | Enable the GuardDuty detector. | `bool` | `true` | no |
| enable_security_hub | Enable Security Hub and subscribe to CIS AWS Foundations Benchmark v3.0.0 and AWS Foundational Security Best Practices v1.0.0. | `bool` | `true` | no |
| environment | Environment label used in resource and audit bucket names (2-12 lowercase characters so <name_prefix>-audit-<environment>-<account>-<region> stays within S3's 63-character limit). | `string` | `"dev"` | no |
| force_destroy_log_buckets | Allow Terraform to delete the audit S3 bucket even when it contains CloudTrail/Config log objects. Keep false for persistent stacks; set true only for ephemeral lab teardown. | `bool` | `false` | no |
| log_retention_days | CloudWatch Logs retention in days for CloudTrail logs. S3 noncurrent versions expire after 90 days. | `number` | `7` | no |
| name_prefix | Start of the names of all resources, for example the name of your company or project. If CI manages them with the roles of iam-oidc, use the same prefix there. | `string` | `"aws-zero-trust"` | no |
| tags | Additional tags applied to security-baseline resources. | `map(string)` | `{}` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| audit_bucket_arn | ARN of the hardened S3 bucket shared by CloudTrail and AWS Config. |
| audit_bucket_name | Name of the hardened S3 bucket shared by CloudTrail and AWS Config. |
| cloudtrail_arn | ARN of the multi-region CloudTrail trail, or null when CloudTrail is disabled. |
| config_recorder_name | Name of the AWS Config configuration recorder, or null when AWS Config is disabled. |
| guardduty_detector_id | ID of the GuardDuty detector, or null when GuardDuty is disabled. |
| security_hub_arn | ARN of the Security Hub account resource, or null when Security Hub is disabled. |
<!-- END_TF_DOCS -->

## Behavior

- **Audit bucket:** `<name_prefix>-audit-<environment>-<account>-<region>`. The limit of the CI roles in [`iam-oidc`](../iam-oidc/README.md) knows this name. It uses `BucketOwnerEnforced`, versioning, all four public-access blocks, SSE-KMS with a bucket key, lifecycle cleanup (`abort_incomplete_multipart_upload` 7 days, noncurrent versions 90 days, each with explicit `filter {}`), and a TLS-only bucket policy. CloudTrail writes under `cloudtrail/AWSLogs/<account>/*`; Config writes under `config/AWSLogs/<account>/Config/*`.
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
