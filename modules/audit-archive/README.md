# Audit archive

A bucket for audit records that nobody can change or delete, not even an administrator. Whoever breaks into a system can often reach its logs too. So evidence belongs in another place.

- **Every record is locked** from the moment it arrives, with [S3 Object Lock](https://docs.aws.amazon.com/AmazonS3/latest/userguide/object-lock.html).
- **One role may add records,** and can do nothing else. If somebody steals it, they cannot read, change or delete what is there.
- **Another role may read them,** and can do nothing else. It is for your auditors.
- **The bucket refuses everybody else,** also administrators with access to all of S3.

## Use it

```hcl
module "archive" {
  source = "github.com/kpdagrt22/aws-zero-trust-landing-zone-tf//modules/audit-archive?ref=v0.2.0"

  bucket_name         = "acme-audit-111122223333"
  retention_days      = 7
  writer_trust_policy = data.aws_iam_policy_document.writer_trust.json
  reader_trust_policy = data.aws_iam_policy_document.reader_trust.json
}

# Who may add records.
data "aws_iam_policy_document" "writer_trust" {
  statement {
    actions = ["sts:AssumeRole"]

    principals {
      type        = "AWS"
      identifiers = ["arn:aws:iam::111122223333:role/backup-job"]
    }
  }
}

# Who may read them.
data "aws_iam_policy_document" "reader_trust" {
  statement {
    actions = ["sts:AssumeRole"]

    principals {
      type        = "AWS"
      identifiers = ["arn:aws:iam::111122223333:role/auditor"]
    }
  }
}
```

[Another example](examples/mcp-gateway/main.tf) has a pod in EKS that adds the records, and people who read them after signing in with a second factor.

## Which lock mode?

| | `GOVERNANCE` (default) | `COMPLIANCE` |
| --- | --- | --- |
| Who can delete a record before its time | An administrator who first changes the bucket policy, and has the permission `s3:BypassGovernanceRetention` | Nobody. Not the root user, not AWS support. |
| Can you make the time shorter? | Yes, in the same way | No, only longer |
| Can you remove the bucket? | Yes, after deleting the records | Only when the last lock has ended, or by closing the AWS account |
| Use it for | Trying it out, and most companies | Rules that ask for records that cannot be deleted |

**Start with `GOVERNANCE` and a few days.** With `COMPLIANCE`, a wrong number cannot be undone: with `retention_days = 3650`, you pay for each record for ten years. A change of `lock_mode` or `retention_days` only counts for new records.

`terraform destroy` fails while there are records in the bucket. That is on purpose.

## Connect the MCP gateway

The [gateway](https://github.com/kpdagrt22/mcp-oauth21-security-gateway) keeps its audit trail in PostgreSQL. This copies the last day into the archive, one file for each day. Run it with the writer role:

```bash
kubectl -n apps exec deployment/mcp-oauth21-security-gateway -- /app/gateway audit -since 24h |
  gzip | aws s3 cp - "s3://<bucket>/mcp-gateway/$(date -u +%F).jsonl.gz"
```

The records in the file are readable, because the gateway decrypts them. In the archive, only the reader role can get them.

A job inside the cluster that needs no access to `kubectl` is [planned](https://github.com/kpdagrt22/mcp-oauth21-security-gateway/issues/48).

<!-- BEGIN_TF_DOCS -->
## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| bucket_name | Name of the bucket. It must be unique in all of AWS, so include the account number or a random part. | `string` | n/a | yes |
| reader_trust_policy | Trust policy (JSON) that says who may use the role that reads records, for example your auditors. | `string` | n/a | yes |
| writer_trust_policy | Trust policy (JSON) that says who may use the role that adds records. | `string` | n/a | yes |
| delete_after_days | Delete records after this many days. Must be more than retention_days. Null keeps them forever. | `number` | `null` | no |
| kms_key_arn | Your own KMS key for the encryption. Its key policy must let IAM policies of the account decide, as the one of the module kms does. Null uses a key of S3, which costs nothing. | `string` | `null` | no |
| lock_mode | GOVERNANCE: somebody with a special permission can still delete records. COMPLIANCE: nobody can, not even the root user or AWS. | `string` | `"GOVERNANCE"` | no |
| retention_days | For how many days nobody can delete a record. It counts from the day the record was added. | `number` | `365` | no |
| tags | Tags for all resources. | `map(string)` | `{}` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| bucket_arn | ARN of the bucket with the records. |
| bucket_name | Name of the bucket with the records. |
| reader_role_arn | Role that reads records and can do nothing else. |
| writer_role_arn | Role that adds records and can do nothing else. |
<!-- END_TF_DOCS -->

## Limits

- **An administrator can still stop new records,** or change the bucket policy to read them or add false ones. The lock protects what is already there. [`security-baseline`](../security-baseline/README.md) records such changes with CloudTrail. For strong separation, put the archive into an account of its own.
- **The writer can add a file with a name that exists.** The old one stays, as an older version. So look at all versions: `aws s3api list-object-versions`.
- **What never arrives is missing.** The archive cannot know that a record was left out. The gateway can: [`audit -verify`](https://github.com/kpdagrt22/mcp-oauth21-security-gateway/blob/main/docs/reference.md#read-the-audit-trail) finds gaps.
- **One region.** If you need a copy in another one, add S3 replication.

## What it costs

Only storage and requests: in Mumbai $0.025 for each GB and month, so a few cents for most gateways. Your own KMS key costs $1 a month more.

## Tests

`terraform test` checks the lock, both roles, and what the bucket refuses. It needs no AWS account:

```bash
cd modules/audit-archive
terraform init -backend=false
terraform test
```

It has never been created in AWS.
