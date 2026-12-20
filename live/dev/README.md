# `live/dev` — 100% Ephemeral Dev Lab

Ephemeral VPC + KMS stack for lab sessions. Everything created here must be destroyed after use with `make destroy-dev` (or `bash scripts/teardown-dev.sh`).

## Remote State

This stack uses a partial S3 backend with fixed key `state/dev/terraform.tfstate`. The bucket, Region, DynamoDB lock table, and encryption flag come from the git-ignored `bootstrap.backend.hcl` at the repository root.

```bash
# From the repository root, using outputs from the bootstrap stack:
terraform -chdir=bootstrap output -raw backend_hcl > bootstrap.backend.hcl
cp live/dev/terraform.tfvars.example live/dev/terraform.tfvars
```

`terraform.tfvars` is git-ignored.

## Plan, Apply, and Mandatory Teardown

```bash
terraform -chdir=live/dev init -backend-config=../../bootstrap.backend.hcl
terraform -chdir=live/dev plan -out=dev.tfplan
terraform -chdir=live/dev apply dev.tfplan

# After the lab session — mandatory:
make destroy-dev
# or: bash scripts/teardown-dev.sh
```

Makefile equivalents: `make plan-dev`, `make apply-dev`, `make destroy-dev`. The teardown script:

1. Verifies `bootstrap.backend.hcl` exists at the repo root.
2. Re-initializes `live/dev` against that backend config.
3. Runs `terraform -chdir=live/dev destroy -auto-approve`.
4. Asserts `terraform -chdir=live/dev state list` is empty; it exits non-zero if any resource remains.

## Resources

- `modules/kms`: platform CMK with 365-day rotation, 7-day deletion window, alias `alias/aws-zero-trust-<environment>-platform`, and a key policy that lets CloudWatch Logs, CloudTrail, and AWS Config use the key.
- `modules/vpc`: two-AZ VPC (`10.20.0.0/16` default), 2 public subnets (no public IP auto-assignment), 2 private subnets, IGW/public route table, no NAT Gateway, locked default security group, HTTPS-only endpoint security group, S3 Gateway Endpoint, optional STS/ECR Interface Endpoints in both AZs, and KMS-encrypted VPC Flow Logs via a dedicated least-privilege role.

## Inputs

| Name | Default | Notes |
| --- | --- | --- |
| `aws_region` | `ap-south-1` | Region for VPC, KMS, and Flow Logs. |
| `environment` | `"dev"` | Used in KMS alias and VPC resource names. |
| `availability_zone_names` | `["ap-south-1a", "ap-south-1b"]` | Exactly two AZ names in `aws_region`; update if changing Region. |
| `vpc_cidr` | `"10.20.0.0/16"` | Must be `/20` or larger. |
| `kms_deletion_window_in_days` | `7` | Validated `7`–`30`. |
| `enable_interface_endpoints` | `true` | STS, ECR API, and ECR Docker endpoints in both AZs. S3 Gateway endpoint is always created. |
| `flow_log_retention_days` | `7` | Lab retention; production should use at least 365 days. |

## Outputs

`vpc_id`, `vpc_arn`, `vpc_cidr_block`, `public_subnet_ids`, `private_subnet_ids`, `s3_endpoint_id`, `interface_endpoint_ids`, `flow_log_group_arn`, `kms_key_id`, `kms_key_arn`, `kms_alias_name`, `kms_alias_arn`.

## Cost and Cleanup

- Interface endpoints: approximately **$0.06/hr** for 3 services across 2 AZs, plus minimal data-processing charges. They should only exist during a lab session.
- KMS CMK: approximately $1/month prorated while active, plus negligible request charges. Scheduled deletion uses a 7-day pending window.
- Flow Logs: CloudWatch Logs ingestion/storage is bounded by the 7-day retention lab setting.
- There is no NAT Gateway. No NAT or always-on endpoint should survive a completed teardown.
- See `docs/adr/ADR-002-vpc-endpoints-cost-security-tradeoff.md` for the full trade-off and production upgrade path.
