# Terraform Remote State Bootstrap

This stack creates the minimum AWS resources needed to store Terraform remote state securely and cheaply in a single account:

- An S3 bucket with a unique name (`<state_bucket_prefix>-<account-id>-<region>`), versioning, SSE-S3 (`AES256`), all four public-access blocks, `BucketOwnerEnforced` ownership, `force_destroy = false`, lifecycle cleanup, and a TLS-only bucket policy.
- A DynamoDB table (`LockID` partition key, `PAY_PER_REQUEST`, server-side encryption, point-in-time recovery) for state locking.
- Two customer-managed IAM policies with only the S3 and DynamoDB actions that the Terraform S3 backend needs:
  - `<state_bucket_prefix>-state-access` may read and write the state. For the apply role.
  - `<state_bucket_prefix>-state-plan` may read the state and take the lock. It cannot change the state or its checksum in the lock table. For the plan role.
- Optional attachment of the read-write policy to existing IAM **roles** via `allowed_role_names`. IAM users are intentionally unsupported.

This stack does not create GitHub OIDC roles or application infrastructure; those belong to later landing-zone phases.

## Prerequisites

- Terraform **>= 1.10.0** (validated locally with Terraform `1.17.3`; CI uses `1.17.3`).
- `hashicorp/aws` provider locked at **`6.75.0`** via `.terraform.lock.hcl` with checksums for both `linux_amd64` and `windows_amd64`.
- Short-lived AWS credentials from IAM Identity Center (`aws sso login`) or an assumed role with permission to create S3 buckets, DynamoDB tables, and IAM policies. Do not use or commit static access keys.
- No AWS apply is run by CI. Run the commands below from a trusted admin workstation after pull-request review.

## Inputs

| Variable | Default | Notes |
| --- | --- | --- |
| `aws_region` | `ap-south-1` | Region for the state bucket, lock table, and IAM policy. |
| `state_bucket_prefix` | `aws-zero-trust-tfstate` | Lowercase S3-safe prefix; account ID and Region are appended. |
| `lock_table_name` | `aws-zero-trust-tf-locks` | DynamoDB table name for state locking. |
| `allowed_role_names` | `[]` | Optional list of **existing** IAM role names to attach the read-write policy to. Leave empty if those roles do not exist yet. |

All resources receive these provider `default_tags`:

```text
Project     = "aws-zero-trust-landing-zone-tf"
Environment = "bootstrap"
ManagedBy   = "terraform"
CostCenter  = "portfolio-lab"
```

## Local Bootstrap Runbook

Run from the repository root with short-lived AWS credentials already active:

```bash
terraform -chdir=bootstrap init
terraform -chdir=bootstrap fmt -check
terraform -chdir=bootstrap validate
terraform -chdir=bootstrap plan -out=bootstrap.tfplan
terraform -chdir=bootstrap apply bootstrap.tfplan
```

Override defaults with `-var` options if needed. Example with an existing role:

```bash
terraform -chdir=bootstrap plan -out=bootstrap.tfplan \
  -var="aws_region=ap-south-1" \
  -var="state_bucket_prefix=aws-zero-trust-tfstate" \
  -var="lock_table_name=aws-zero-trust-tf-locks" \
  -var='allowed_role_names=["existing-terraform-role"]'
```

After apply, export the rendered backend settings:

```bash
terraform -chdir=bootstrap output -raw backend_hcl > bootstrap.backend.hcl
terraform -chdir=bootstrap output
```

`bootstrap.backend.hcl` is git-ignored and contains account-specific resource names. Do not commit it.

### Bootstrap Stack State

The bootstrap stack creates the remote backend, so it cannot store its own state there on the first run. Its local `bootstrap/terraform.tfstate` file is git-ignored. Keep it on a trusted admin workstation or in an approved secure backup location; never commit it.

### Consuming the Remote Backend

Each downstream stack should declare a partial S3 backend with a stack-unique key beginning with `state/` (the IAM policy only permits object actions under that prefix):

```hcl
terraform {
  backend "s3" {
    key = "state/live/terraform.tfstate"
  }
}
```

Then initialize with the rendered `bootstrap.backend.hcl` (which supplies `bucket`, `region`, `dynamodb_table`, and `encrypt = true`):

```bash
terraform -chdir=live init -backend-config=../bootstrap.backend.hcl
```

Attach `state_access_policy_arn` to the role that runs `terraform apply` and `state_plan_policy_arn` to the role that runs `terraform plan`. For roles that already exist and apply, you can use `allowed_role_names` instead.

## Locking Trade-off: DynamoDB vs. Native S3 Lockfiles

- **Today:** this stack creates a DynamoDB lock table and renders `dynamodb_table` in `bootstrap.backend.hcl`, which works across Terraform versions and gives explicit lock state visibility.
- **Terraform 1.10+ native locking:** the S3 backend supports `use_lockfile = true`, using S3 conditional writes for lock files and removing the DynamoDB dependency. Both policies already allow the lock files (`state/*.tflock`), so new stacks can adopt `use_lockfile = true` instead of `dynamodb_table`.
- **Migration path:** after all consumers run Terraform >= 1.10 and are moved to `use_lockfile = true`, remove `dynamodb_table` from backend configurations and retire the lock table in a reviewed follow-up change. DynamoDB costs for on-demand locking are negligible but not zero; the table is retained here for compatibility and explicit locking.

## Security and Cost Notes

- **No KMS CMK in bootstrap:** S3 uses SSE-S3 (`AES256`) and DynamoDB uses AWS-owned encryption to avoid recurring customer-managed KMS key charges (about $1/month per CMK plus request costs). This keeps the baseline near zero cost.
- **Upgrade path to KMS CMK:** when `kms-baseline` lands, create a CMK with rotation and a least-privilege key policy, switch the bucket encryption to `aws:kms`, set `kms_key_arn` on the DynamoDB table, add the required `kms:Decrypt` / `kms:GenerateDataKey` permissions to the state-access policy, and remove the related Checkov skips.
- **Cost guardrails:** `force_destroy = false`; noncurrent state versions expire after 90 days; incomplete multipart uploads abort after 7 days; DynamoDB is on-demand with PITR enabled; no NAT gateways, no cross-region replication, no access-logging bucket, and no event-notification pipeline are created by this stack.
- **Teardown:** `terraform -chdir=bootstrap destroy` only after no downstream stack uses the bucket or lock table. Because the bucket is versioned and `force_destroy = false`, delete all object versions and delete markers first. Retain the rendered `bootstrap.backend.hcl` only if you intentionally re-import resources.

### Checkov Skips

Inline `#checkov:skip` annotations appear only on the resources below, each with its architectural reason:

| Check | Resource | Reason |
| --- | --- | --- |
| `CKV_AWS_18` | `aws_s3_bucket.state` | Avoids a second cost-bearing access-log bucket; account-level CloudTrail is planned in the audit phase. |
| `CKV_AWS_144` | `aws_s3_bucket.state` | Single-account, single-region lab omits cross-region replication cost; state is versioned and reproducible from IaC. |
| `CKV_AWS_145` | `aws_s3_bucket.state` | SSE-S3 avoids the recurring KMS CMK charge; KMS upgrade path documented above. |
| `CKV2_AWS_62` | `aws_s3_bucket.state` | Avoids extra Lambda/SNS event-notification cost in bootstrap; CloudTrail coverage is planned. |
| `CKV_AWS_119` | `aws_dynamodb_table.lock` | AWS-owned encryption avoids the recurring KMS CMK charge; KMS upgrade path documented above. |

## Local Verification Commands

```bash
terraform fmt -check -recursive
terraform -chdir=bootstrap init -backend=false
terraform -chdir=bootstrap validate
tflint --init && tflint --chdir=bootstrap
checkov -d bootstrap --compact
gitleaks detect --source . --verbose
```
