# ADR-002: VPC Endpoints vs. NAT Gateway Cost/Security Trade-off

- **Status:** Proposed (to become Accepted on merge)
- **Date:** 2026-12-20
- **Deciders:** @kpdagrt22
- **Technical story:** PR #3 (`feat/foundation-vpc-kms-budgets`)
- **Supersedes:** N/A

## Context

The ephemeral dev lab needs private subnets that can reach AWS APIs for STS, ECR, and S3 without exposing workloads to the public internet. The two common ways to provide that access are a NAT Gateway with an Internet Gateway, or VPC endpoints that keep AWS service traffic on the AWS network.

The lab is intentionally torn down after each session. A persistent NAT Gateway and its data-processing charges would dominate the cost of an otherwise near-zero-cost stack, while a public NAT path would add an unnecessary internet egress route that must be secured and monitored.

## Decision Drivers

- Keep the ephemeral dev lab near zero cost while running and fully destroyable afterwards.
- Keep private-subnet AWS API traffic off the public internet.
- Follow SCS-C02 defense-in-depth principles: private DNS, least-privilege security groups, encrypted Flow Logs, and no implicit ingress or egress.
- Leave a clear production upgrade path for multi-AZ and centralized endpoint architectures.
- Avoid always-on cost sinks by default in every module.

## Considered Options

1. **NAT Gateway per AZ + Internet Gateway:** private subnets route `0.0.0.0/0` through NAT Gateways.
2. **Gateway + Interface VPC Endpoints, no NAT Gateway:** S3 uses a free Gateway endpoint; STS, ECR API, and ECR Docker use Interface endpoints in both AZs.
3. **Centralized shared endpoints:** a shared services VPC hosts endpoints for many workload accounts via AWS RAM and PrivateLink.

## Decision

Chosen option: **Option 2 — S3 Gateway Endpoint plus toggleable STS/ECR Interface Endpoints, with zero NAT Gateways by default.**

- The VPC has two public subnets (public IP auto-assignment disabled) for future load-balancer needs and two private subnets with no internet route. AZ selection is pinned to two named AZs filtered by `state = "available"` so subnet placement is deterministic and does not silently expand when AWS adds zones.
- S3 Gateway Endpoint is always attached to both private route tables and costs nothing per hour.
- Interface Endpoints for `sts`, `ecr.api`, and `ecr.dkr` are enabled by default (`enable_interface_endpoints = true`), placed in both private subnets, use private DNS, and share an HTTPS-only endpoint security group.
- The default security group is locked down with zero ingress and zero egress rules. The endpoint security group allows TCP 443 only from the VPC CIDR; there are no `0.0.0.0/0` ingress rules and no SSH (22) rules.
- VPC Flow Logs (`traffic_type = "ALL"`) are delivered to a KMS-encrypted CloudWatch log group using a dedicated role scoped to that log group.

### Cost Comparison (list-price order of magnitude, USD)

The table has the prices of `us-east-1`. In `ap-south-1`, the default region, a NAT Gateway costs $0.056/hr and an interface endpoint $0.013/hr per AZ (December 2026). That makes about $82 a month for two NAT Gateways and $57 for the six endpoints, so the decision is the same.

| Component | Approximate cost | Notes |
| --- | --- | --- |
| NAT Gateway | ~$0.045/hr per AZ (~$32/month per AZ) + ~$0.045/GB data processing | Two-AZ HA baseline is ~$65/month before data fees and is always on. |
| S3 Gateway Endpoint | **$0/hr** | No data-processing fee; route-table association only. |
| 3 Interface Endpoints across 2 AZs | **≈ $0.06/hr** (`3 × 2 × $0.01/hr`) + data-processing fees | With the ephemeral destroy harness, a 4-hour lab session is about $0.24 for endpoint hours instead of a persistent NAT Gateway. |
| VPC Flow Logs to CloudWatch Logs | Small ingestion/storage charge; KMS CMK ~$1/month prorated | Log group retention defaults to 7 days for the lab to bound storage cost. |

The interface endpoints are destroyed after each lab session; if left running 24/7, their hourly charge would be roughly $44/month, which is still competitive with two NAT Gateways while removing public internet egress from the private subnets.

### Security Rationale

- Traffic to S3, STS, and ECR stays on private AWS connectivity rather than traversing a NAT Gateway and the public internet.
- Private DNS resolves the interface endpoints inside the VPC; the S3 Gateway endpoint adds prefix-list routes to the private route tables.
- There is no default route from private subnets to the Internet Gateway and no NAT Gateway to create one.
- The default security group is explicitly empty, the endpoint security group permits only TCP 443 from the VPC CIDR, and descriptions are present on every group and rule.
- Flow Logs provide network visibility and are encrypted with the platform KMS CMK.

## Consequences

### Positive

- Near-zero idle cost for the dev network and predictable per-session endpoint spend.
- Reduced attack surface: no NAT, no public IP auto-assignment, no SSH rules, no public ingress.
- Clear, reusable module boundary for production network stacks.

### Negative / Trade-offs

- Interface endpoint hours accumulate if the dev stack is left running; the teardown harness is mandatory after each session.
- Interface endpoints cover only STS, ECR API, and ECR Docker; new AWS services require adding endpoints or extending the module in a reviewed change.
- CloudWatch Logs retention defaults to 7 days for the lab, below the one-year guidance used by production baselines; `CKV_AWS_338` is skipped inline with this cost justification.
- S3 Gateway endpoints are Regional and route-table based; cross-Region S3 access would need additional route tables or endpoints.

### Security and Cost Impact

- **Security posture:** Private-subnet AWS API traffic avoids the public internet; security groups and the default security group are deny-by-default; Flow Logs are KMS-encrypted and delivered through a least-privilege role.
- **Expected AWS cost:** While running, 3 Interface Endpoints × 2 AZs ≈ $0.06/hr plus minimal data processing, a prorated KMS CMK charge (~$1/month), and small Flow Logs ingestion. After `make destroy-dev`, recurring network cost is $0; KMS key deletion follows a 7-day pending window.
- **Operational ownership:** Platform engineering owns endpoint service coverage, teardown discipline, and retention changes. `scripts/teardown-dev.sh` verifies state is empty after destroy.

## Upgrade Path

1. **Production retention and KMS:** raise Flow Logs retention to at least 365 days (or export to a central log archive), remove the `CKV_AWS_338` skip, and use a 30-day KMS deletion window.
2. **Multi-AZ production network:** keep one private route table per AZ; add Interface endpoints per AZ; if workloads require third-party internet egress, add a reviewed NAT Gateway or egress proxy with Flow Logs, egress firewall, and budget guardrails rather than defaulting to NAT.
3. **Centralized endpoints:** move endpoints into a shared services VPC and share them with spoke accounts through AWS RAM/PrivateLink, with Route 53 Resolver DNS rules and centralized ownership.
4. **Centralized logging:** deliver Flow Logs to a dedicated log-archive account/bucket or organization trail while preserving KMS encryption and least-privilege roles.

## Links

- [ADR template](000-template.md)
- [ADR-001: GitHub OIDC vs. static keys](ADR-001-github-oidc-vs-static-keys.md)
- PR #3 (`feat/foundation-vpc-kms-budgets`): `modules/vpc`, `modules/kms`, and `live/dev`
