# Terraform Remote State Bootstrap

This stack creates the minimum AWS resources needed to store Terraform remote state securely and cheaply in a single account:

- An S3 bucket with a unique name (`<state_bucket_prefix>-<account-id>-<region>`), versioning, SSE-S3 (`AES256`), all four public-access blocks, `BucketOwnerEnforced` ownership, `force_destroy = false`, lifecycle cleanup, and a TLS-only bucket policy.
- Two customer-managed IAM policies with only the S3 actions that the Terraform S3 backend needs:
  - `<state_bucket_prefix>-state-access` may read and write the state. For the apply role.
  - `<state_bucket_prefix>-state-plan` may read the state and take the lock. It cannot change the state. For the plan role.
- Optional attachment of the read-write policy to existing IAM **roles** via `allowed_role_names`. IAM users are intentionally unsupported.

This stack does not create GitHub OIDC roles or application infrastructure; those belong to later landing-zone phases.

## Prerequisites

- Terraform **>= 1.10.0** (validated locally with Terraform `1.17.3`; CI uses `1.17.3`).
- `hashicorp/aws` provider locked at **`6.75.0`** via `.terraform.lock.hcl` with checksums for both `linux_amd64` and `windows_amd64`.
- Short-lived AWS credentials from IAM Identity Center (`aws sso login`) or an assumed role with permission to create S3 buckets and IAM policies. Do not use or commit static access keys.
- No AWS apply is run by CI. Run the commands below from a trusted admin workstation after pull-request review.

## Inputs

| Variable | Default | Notes |
| --- | --- | --- |
| `aws_region` | `ap-south-1` | Region for the state bucket. |
| `state_bucket_prefix` | `aws-zero-trust-tfstate` | Lowercase S3-safe prefix; account ID and Region are appended. |
| `lock_table_name` | `null` | Only to [move a setup from before v0.2.0](#move-from-the-dynamodb-table). |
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

Then initialize with the rendered `bootstrap.backend.hcl` (which supplies `bucket`, `region`, `encrypt = true` and `use_lockfile = true`):

```bash
terraform -chdir=live init -backend-config=../bootstrap.backend.hcl
```

Attach `state_access_policy_arn` to the role that runs `terraform apply` and `state_plan_policy_arn` to the role that runs `terraform plan`. For roles that already exist and apply, you can use `allowed_role_names` instead.

## The lock

Terraform takes a lock before it reads or changes a state, so that two people cannot change it at the same time. The lock is a small file next to the state, `terraform.tfstate.tflock`, that Terraform creates and deletes again. S3 refuses to create it a second time.

If Terraform was killed, the file stays. Make sure that nobody else is working, and then use the ID from the error message: `terraform force-unlock <id>`.

### Move from the DynamoDB table

Before v0.2.0, the lock was in a DynamoDB table. **The two kinds of lock don't know each other:** somebody with the old settings and somebody with only the new ones can change the state at the same time. So use both, until everybody has the new settings.

1. **Keep the table.** Put this into `bootstrap/terraform.tfvars`, which Git ignores:

   ```hcl
   lock_table_name = "aws-zero-trust-tf-locks"
   ```

   Then plan. The plan must not destroy anything. It says that the table has moved to `aws_dynamodb_table.lock[0]`.

   ```bash
   terraform -chdir=bootstrap plan -out=bootstrap.tfplan
   terraform -chdir=bootstrap apply bootstrap.tfplan
   terraform -chdir=bootstrap output -raw backend_hcl > bootstrap.backend.hcl
   ```

2. **Use both locks.** Everybody who works with the state needs the new `bootstrap.backend.hcl`, also CI. Then in each stack:

   ```bash
   terraform -chdir=live/foundation init -reconfigure -backend-config=../../bootstrap.backend.hcl
   ```

3. **Use only the new one,** when everybody has done step 2: delete the line `dynamodb_table` from `bootstrap.backend.hcl`, and repeat step 2 with it. Do this for everybody at about the same time: the table also has a checksum of the state, and nobody updates it any more. Who still uses both then gets the error `state data in S3 does not have the expected content`. Nothing is broken, and step 3 solves it.
4. **Delete the table,** when everybody has done step 3: delete the line from `bootstrap/terraform.tfvars`, then plan and apply. The plan destroys the table and the rights for it.
5. **Update `live/foundation` last:** `make plan-foundation`, `make apply-foundation`. After that, the CI roles cannot use DynamoDB any more.

## Security and Cost Notes

- **No KMS CMK in bootstrap:** S3 uses SSE-S3 (`AES256`) to avoid recurring customer-managed KMS key charges (about $1/month per CMK plus request costs). This keeps the baseline near zero cost.
- **Upgrade path to KMS CMK:** when `kms-baseline` lands, create a CMK with rotation and a least-privilege key policy, switch the bucket encryption to `aws:kms`, add the required `kms:Decrypt` / `kms:GenerateDataKey` permissions to the state-access policy, and remove the related Checkov skips.
- **Cost guardrails:** `force_destroy = false`; noncurrent state versions expire after 90 days; incomplete multipart uploads abort after 7 days; no NAT gateways, no cross-region replication, no access-logging bucket, and no event-notification pipeline are created by this stack.
- **Teardown:** `terraform -chdir=bootstrap destroy` only after no downstream stack uses the bucket. Because the bucket is versioned and `force_destroy = false`, delete all object versions and delete markers first. Retain the rendered `bootstrap.backend.hcl` only if you intentionally re-import resources.

### Checkov Skips

Inline `#checkov:skip` annotations appear only on the resources below, each with its architectural reason:

| Check | Resource | Reason |
| --- | --- | --- |
| `CKV_AWS_18` | `aws_s3_bucket.state` | Avoids a second cost-bearing access-log bucket; account-level CloudTrail is planned in the audit phase. |
| `CKV_AWS_144` | `aws_s3_bucket.state` | Single-account, single-region lab omits cross-region replication cost; state is versioned and reproducible from IaC. |
| `CKV_AWS_145` | `aws_s3_bucket.state` | SSE-S3 avoids the recurring KMS CMK charge; KMS upgrade path documented above. |
| `CKV2_AWS_62` | `aws_s3_bucket.state` | Avoids extra Lambda/SNS event-notification cost in bootstrap; CloudTrail coverage is planned. |
| `CKV_AWS_119` | `aws_dynamodb_table.lock` | AWS-owned encryption avoids the recurring KMS CMK charge. The table is only there while you move. |

## Local Verification Commands

```bash
terraform fmt -check -recursive
terraform -chdir=bootstrap init -backend=false
terraform -chdir=bootstrap validate
tflint --init && tflint --chdir=bootstrap
checkov -d bootstrap --compact
gitleaks detect --source . --verbose
```
