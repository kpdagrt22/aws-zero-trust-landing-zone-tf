# `vpc` Terraform Module

Reusable two-AZ zero-trust VPC with private-by-default subnets, no NAT Gateway, a locked-down default security group, VPC endpoints for S3/STS/ECR, and KMS-encrypted Flow Logs.

## Architecture

- One VPC (`10.20.0.0/16` by default) with DNS support and DNS hostnames enabled.
- Two public subnets across two AZs pinned by name (`availability_zone_names`, validated against the `state = "available"` AZ data source), with `map_public_ip_on_launch = false`, an Internet Gateway, and one public route table.
- Two private subnets across the same two AZs, each associated with its own private route table. No NAT Gateway or default internet route is created.
- `aws_default_security_group` is locked down with zero ingress and zero egress rules.
- A dedicated endpoint security group allows only TCP 443 from the VPC CIDR, with zero `0.0.0.0/0` ingress and no SSH rules.
- S3 Gateway endpoint is always created and attached to both private route tables (free).
- Optional (`enable_interface_endpoints = true`) Interface endpoints for `sts`, `ecr.api`, and `ecr.dkr` in both private subnets, with private DNS enabled and the HTTPS-only endpoint security group attached.
- VPC Flow Logs (`traffic_type = "ALL"`) are delivered to a KMS-encrypted CloudWatch log group through a dedicated least-privilege IAM role scoped to that log group.

## Inputs

| Name | Type | Default | Description |
| --- | --- | --- | --- |
| `environment` | `string` | `"dev"` | Environment label used in resource names. |
| `availability_zone_names` | `list(string)` | `["ap-south-1a", "ap-south-1b"]` | Exactly two distinct AZ names in the configured Region; must match the provider Region. |
| `vpc_cidr` | `string` | `"10.20.0.0/16"` | IPv4 CIDR block; must be `/20` or larger. |
| `enable_interface_endpoints` | `bool` | `true` | Create STS, ECR API, and ECR Docker Interface endpoints. |
| `kms_key_arn` | `string` | required | KMS key ARN for the Flow Logs CloudWatch log group. |
| `flow_log_retention_days` | `number` | `7` | CloudWatch Logs retention for Flow Logs. |
| `tags` | `map(string)` | `{}` | Additional tags applied to VPC resources. |

## Outputs

| Name | Description |
| --- | --- |
| `vpc_id` | VPC ID. |
| `vpc_arn` | VPC ARN. |
| `vpc_cidr_block` | VPC IPv4 CIDR. |
| `public_subnet_ids` | Public subnet IDs in AZ order. |
| `private_subnet_ids` | Private subnet IDs in AZ order. |
| `s3_endpoint_id` | S3 Gateway endpoint ID. |
| `interface_endpoint_ids` | Map of interface service name to endpoint ID. |
| `flow_log_group_arn` | ARN of the encrypted Flow Logs log group. |

## Cost and Retention Notes

- Private subnets use S3 Gateway and Interface endpoints instead of a NAT Gateway; see `docs/adr/ADR-002-vpc-endpoints-cost-security-tradeoff.md` for the quantified trade-off.
- Flow Logs retention defaults to 7 days for the ephemeral dev lab instead of one year. The log group carries an inline `CKV_AWS_338` Checkov skip with this justification; production stacks should raise `flow_log_retention_days` to at least 365.

## Usage

```hcl
module "vpc" {
  source = "../../modules/vpc"

  environment                = "dev"
  availability_zone_names    = ["ap-south-1a", "ap-south-1b"]
  vpc_cidr                   = "10.20.0.0/16"
  kms_key_arn                = module.kms.key_arn
  enable_interface_endpoints = true
  flow_log_retention_days    = 7
  tags = {
    Project = "aws-zero-trust-landing-zone-tf"
  }
}
```
