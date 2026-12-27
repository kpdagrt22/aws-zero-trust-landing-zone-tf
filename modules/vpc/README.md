# `vpc` Terraform Module

Reusable two-AZ zero-trust VPC with private-by-default subnets, no NAT Gateway, a locked-down default security group, VPC endpoints for S3/STS/ECR, and KMS-encrypted Flow Logs.

## Use it

The key is for the log of connections. You can use one that you have.

```hcl
module "kms" {
  source = "github.com/kpdagrt22/aws-zero-trust-landing-zone-tf//modules/kms?ref=main" # it will be in v0.2.0

  name_prefix             = "acme"
  environment             = "prod"
  deletion_window_in_days = 30
}

module "vpc" {
  source = "github.com/kpdagrt22/aws-zero-trust-landing-zone-tf//modules/vpc?ref=main" # it will be in v0.2.0

  name_prefix             = "acme"
  environment             = "prod"
  availability_zone_names = ["eu-central-1a", "eu-central-1b"] # in the region of your provider
  kms_key_arn             = module.kms.key_arn
  flow_log_retention_days = 365
}
```

The private access to STS and ECR costs about $57 a month in Mumbai. Without it: `enable_interface_endpoints = false`.

<!-- BEGIN_TF_DOCS -->
## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| kms_key_arn | ARN of the KMS key used to encrypt the VPC Flow Logs CloudWatch log group. | `string` | n/a | yes |
| availability_zone_names | Exactly two Availability Zone names in the configured Region used to pin deterministic AZ selection. | `list(string)` | ```[ "ap-south-1a", "ap-south-1b" ]``` | no |
| enable_interface_endpoints | Create Interface VPC endpoints for STS, ECR API, and ECR Docker in both private subnets. The S3 Gateway endpoint is always created. | `bool` | `true` | no |
| environment | Environment label used in resource names. | `string` | `"dev"` | no |
| flow_log_retention_days | Retention in days for the VPC Flow Logs CloudWatch log group. Defaults to 7 days to keep the ephemeral lab inexpensive. | `number` | `7` | no |
| name_prefix | Start of the names of all resources, for example the name of your company or project. If CI manages them with the roles of iam-oidc, use the same prefix there. | `string` | `"aws-zero-trust"` | no |
| tags | Additional tags applied to VPC resources. | `map(string)` | `{}` | no |
| vpc_cidr | IPv4 CIDR block for the VPC. Must be /20 or larger so four subnets can be carved out. | `string` | `"10.20.0.0/16"` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| flow_log_group_arn | ARN of the KMS-encrypted CloudWatch log group receiving VPC Flow Logs. |
| interface_endpoint_ids | Map of interface service name to VPC endpoint ID. |
| private_subnet_ids | IDs of the two private subnets with no NAT or internet route. |
| public_subnet_ids | IDs of the two public subnets (public IP auto-assignment disabled). |
| s3_endpoint_id | ID of the S3 Gateway VPC endpoint attached to the private route tables. |
| vpc_arn | ARN of the landing-zone VPC. |
| vpc_cidr_block | IPv4 CIDR block of the landing-zone VPC. |
| vpc_id | ID of the landing-zone VPC. |
<!-- END_TF_DOCS -->

## Architecture

- One VPC (`10.20.0.0/16` by default) with DNS support and DNS hostnames enabled.
- Two public subnets across two AZs pinned by name (`availability_zone_names`, validated against the `state = "available"` AZ data source), with `map_public_ip_on_launch = false`, an Internet Gateway, and one public route table.
- Two private subnets across the same two AZs, each associated with its own private route table. No NAT Gateway or default internet route is created.
- `aws_default_security_group` is locked down with zero ingress and zero egress rules.
- A dedicated endpoint security group allows only TCP 443 from the VPC CIDR, with zero `0.0.0.0/0` ingress and no SSH rules.
- S3 Gateway endpoint is always created and attached to both private route tables (free).
- Optional (`enable_interface_endpoints = true`) Interface endpoints for `sts`, `ecr.api`, and `ecr.dkr` in both private subnets, with private DNS enabled and the HTTPS-only endpoint security group attached.
- VPC Flow Logs (`traffic_type = "ALL"`) are delivered to a KMS-encrypted CloudWatch log group through a dedicated least-privilege IAM role scoped to that log group.

## Cost and Retention Notes

- Private subnets use S3 Gateway and Interface endpoints instead of a NAT Gateway; see `docs/adr/ADR-002-vpc-endpoints-cost-security-tradeoff.md` for the quantified trade-off.
- Flow Logs retention defaults to 7 days for the ephemeral dev lab instead of one year. The log group carries an inline `CKV_AWS_338` Checkov skip with this justification; production stacks should raise `flow_log_retention_days` to at least 365.
