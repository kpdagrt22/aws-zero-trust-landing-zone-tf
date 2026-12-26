# AWS Zero-Trust Landing Zone

![Terraform](https://img.shields.io/badge/Terraform-1.17.3-844FBA?logo=terraform&logoColor=white)
![AWS Provider](https://img.shields.io/badge/hashicorp%2Faws-6.75.0-FF9900?logo=amazonwebservices&logoColor=white)
![OIDC only](https://img.shields.io/badge/AWS%20credentials-OIDC%20only-2EA44F)
![Security and Lint](https://github.com/kpdagrt22/aws-zero-trust-landing-zone-tf/actions/workflows/security-and-lint.yml/badge.svg?branch=main)
![License](https://img.shields.io/badge/License-Apache%202.0-blue.svg)

![Roadmap](https://img.shields.io/badge/roadmap-foundation%20%7C%20security%20%7C%20cost%20guardrails-2EA44F)
![Lifecycle](https://img.shields.io/badge/lab-ephemeral%20with%20one--command%20teardown-1D76DB)

A modular, review-gated AWS security landing zone built in Terraform. It combines GitHub Actions OIDC with split plan/apply IAM roles, a least-privilege permissions boundary, encrypted remote state, AWS Budgets guardrails, a KMS CMK, a private-by-default two-AZ VPC with VPC endpoints and Flow Logs, and a multi-service security baseline (CloudTrail, GuardDuty, AWS Config, and Security Hub).

## Executive Summary

This repository demonstrates how to build a production-minded AWS foundation without long-lived access keys or implicit trust:

- **Persistent control plane** (`live/foundation/`): near-zero-cost GitHub Actions OIDC roles, a CI permissions boundary, and a monthly AWS Cost budget with tiered email notifications.
- **Ephemeral dev lab** (`live/dev/`): 100% disposable KMS, VPC, and security-baseline resources, destroyed after each session with one command.
- **Bootstrap state layer** (`bootstrap/`): hardened S3 remote state and DynamoDB locking, deliberately kept near zero cost with SSE-S3 and no KMS CMK in bootstrap.
- **Policy and supply-chain gates**: Gitleaks, Terraform fmt/validate, TFLint, and Checkov with soft-fail disabled run on every pull request before merge.

No workflow applies Terraform automatically. The operator runs bootstrap, foundation, and dev plans/applies from a trusted workstation using short-lived AWS IAM Identity Center credentials. **No AWS credentials or account IDs are stored in this repository.**

## Certification Alignment

| Certification / domain | Where it is demonstrated |
| --- | --- |
| **AWS Certified Security – Specialty (SCS-C02): Detection** | Multi-region CloudTrail with log-file validation and KMS encryption, GuardDuty, AWS Config, Security Hub (CIS v3.0.0 + FSBP v1.0.0), VPC Flow Logs, CloudTrail CloudWatch Logs. |
| **SCS-C02: Incident Response** | Centralized audit bucket/prefixes, encrypted log groups, network Flow Logs, deterministic teardown and state-empty assertion. |
| **SCS-C02: Infrastructure Security** | Two-AZ VPC, public IP auto-assignment disabled, no NAT Gateway, locked default security group, HTTPS-443-only endpoint SG, no SSH or `0.0.0.0/0` ingress, S3/STS/ECR endpoints. |
| **SCS-C02: Identity and Access Management** | GitHub OIDC federation, repo-scoped plan role, exact-branch apply role, permissions boundary, no IAM users or static keys. |
| **SCS-C02: Data Protection** | KMS CMK with 365-day rotation, confused-deputy-safe key policy, SSE-KMS audit bucket with bucket key, TLS-only bucket policy, encrypted Flow Logs and CloudTrail logs. |
| **SCS-C02: Management and Security Governance** | AWS Budgets thresholds, mandatory tagging, ADRs, CI policy gates, PR-based change control, teardown runbooks. |
| **HashiCorp Terraform Associate** | Reusable modules with typed/validated variables and outputs, provider/version constraints, remote S3 backend + DynamoDB locking, cross-platform lock files, plan/apply/destroy workflows, module composition in `live/`. |

## Architecture

```mermaid
flowchart TB
    subgraph Workstation["Operator workstation · short-lived IAM Identity Center session"]
        BOOT["bootstrap/<br/>S3 remote state · DynamoDB lock table · state-access IAM policy"]
        FOUND["live/foundation/<br/>persistent: OIDC roles · permissions boundary · monthly budget"]
        DEV["live/dev/<br/>ephemeral: KMS CMK · zero-trust VPC · security baseline"]
        BOOT -->|"bootstrap.backend.hcl"| FOUND
        BOOT -->|"bootstrap.backend.hcl"| DEV
    end

    subgraph GitHub["GitHub"]
        CI["security-and-lint<br/>Gitleaks · fmt · validate · TFLint · Checkov"]
        VERIFY["AWS OIDC Verify (manual)<br/>workflow_dispatch"]
    end

    subgraph AWS["AWS account · ap-south-1 by default"]
        IAM["iam-oidc<br/>plan role · apply role · permissions boundary"]
        BUDGET["budgets<br/>monthly COST budget · alert emails"]
        KMS["kms<br/>platform CMK · 365-day rotation"]
        VPC["vpc<br/>2 AZs · no NAT · S3/STS/ECR endpoints · Flow Logs"]
        SEC["security-baseline<br/>CloudTrail · GuardDuty · Config · Security Hub"]
        KMS --> VPC
        KMS --> SEC
    end

    CI -->|"required check before merge"| VERIFY
    VERIFY -->|"short-lived OIDC session"| IAM
    FOUND --> IAM
    FOUND --> BUDGET
    DEV --> KMS
    DEV --> VPC
    DEV --> SEC
```

**Lifecycle model**

1. `bootstrap/` runs once with a short-lived admin session and creates the remote S3 state bucket, DynamoDB lock table, and state-access IAM policy. Its own local state is git-ignored.
2. `live/foundation/` uses the remote backend and creates persistent, near-zero-cost CI identity (`modules/iam-oidc`) and budget guardrails (`modules/budgets`).
3. `live/dev/` uses the remote backend and creates the disposable lab (`modules/kms`, `modules/vpc`, `modules/security-baseline`). `make destroy-dev` tears it down and fails if any resource remains.

## Module Inventory

| Module / stack | Lifecycle | Responsibility | Primary zero-trust control |
| --- | --- | --- | --- |
| `bootstrap/` | One-time, local state | S3 state bucket (versioning, SSE-S3, public-access block, TLS-only policy, lifecycle), DynamoDB lock table (PITR, SSE), two scoped state IAM policies: read-write for apply, read and lock for plan | Hardened, low-cost remote state with deterministic access |
| `modules/iam-oidc/` | Persistent via `live/foundation` | Conditional GitHub OIDC provider, plan role (`StringLike` repo subject), apply role (`StringEquals` exact branch + audience), shared permissions boundary, optional state policy attachment | No static credentials; least-privilege CI identity |
| `modules/budgets/` | Persistent via `live/foundation` | Monthly `COST` budget at $50 default; ACTUAL 20/50/100% and FORECASTED 80/100% email notifications | Spend visibility and early-warning cost control |
| `modules/kms/` | Ephemeral via `live/dev` | Platform CMK with 365-day rotation, lab-friendly 7-day deletion window, alias, root/CloudWatch Logs/CloudTrail/Config key policy | Encryption with explicit service principals and confused-deputy conditions |
| `modules/vpc/` | Ephemeral via `live/dev` | Two pinned AZs, 2 public + 2 private subnets, IGW/public route table, zero NAT Gateways, locked default SG, HTTPS-only endpoint SG, S3 Gateway + optional STS/ECR Interface endpoints, KMS-encrypted Flow Logs via scoped IAM role | Private-by-default network; no implicit internet path |
| `modules/security-baseline/` | Ephemeral via `live/dev` | Shared hardened audit S3 bucket, multi-region CloudTrail, GuardDuty, AWS Config, Security Hub (CIS v3.0.0 + FSBP v1.0.0) | Continuous audit, configuration, threat detection, and posture management |

## Security Controls and Zero-Trust Guardrails

| Control | Implementation | Verification / evidence |
| --- | --- | --- |
| Zero static AWS credentials | GitHub Actions OIDC provider; plan/apply roles use short-lived STS sessions; no IAM users or access keys | `modules/iam-oidc`, manual `aws-oidc-verify.yml` workflow, CI secret scanning |
| Split CI privileges | Plan role may read AWS and the state and take the state lock, but not write the state; apply role is trusted only for `repo:<org>/<repo>:ref:refs/heads/main` with `StringEquals` on `aud` and `sub` | OIDC trust policies, `terraform test` in `bootstrap` and `modules/iam-oidc`, ADR-001 |
| Permissions boundary | Explicit allowlists for scoped landing-zone services; explicit denies for account/billing/org takeover, static IAM users/keys, and disabling/deleting CloudTrail, GuardDuty, Security Hub, or KMS keys; also denies changes to trail settings, the Config recorder, KMS key policies, log groups, and the audit bucket; global actions use `aws:PrincipalAccount`, regional use `aws:RequestedRegion` | `modules/iam-oidc/main.tf`, `terraform test` in `modules/iam-oidc`, Checkov IAM checks |
| KMS key protection | 365-day automatic rotation, least-privilege key policy with SourceAccount and encryption-context conditions; CloudTrail `DescribeKey` split from log encryption for multi-region safety | `modules/kms/main.tf`, Checkov `CKV_AWS_7`, `CKV_AWS_33`, `CKV_AWS_227` |
| Private networking only | No NAT Gateway; private subnets have no internet route; S3 Gateway endpoint + STS/ECR Interface endpoints; no SSH rules; no `0.0.0.0/0` ingress; default SG locked | `modules/vpc/main.tf`, ADR-002 |
| Data protection at rest and in transit | KMS CMK SSE-KMS on audit bucket with bucket key; SSE-KMS CloudWatch log groups; TLS-only audit bucket policy; encrypted VPC Flow Logs | `modules/kms`, `modules/security-baseline`, `modules/vpc` |
| Audit and detection | Multi-region CloudTrail with log-file validation + CloudWatch Logs; GuardDuty (`SIX_HOURS`); AWS Config (all supported + global resource types); Security Hub with CIS v3.0.0 and FSBP v1.0.0 | `modules/security-baseline`, Security Hub standards ARNs, Config delivery channel |
| Supply-chain and IaC gates | Gitleaks, `terraform fmt -check -recursive`, `terraform validate` per root, TFLint, Checkov with `soft_fail: false`; all GitHub Actions pinned to full 40-char SHAs | `.github/workflows/security-and-lint.yml`, branch protection |
| Change control and disclosure | PR-only `main`, required `security-and-lint` check, force pushes/deletions blocked, private vulnerability disclosure in `SECURITY.md` | GitHub branch protection, `SECURITY.md` |

## AWS Cost Governance

| Component | Estimated cost | Guardrail |
| --- | --- | --- |
| OIDC provider, IAM roles/policy, permissions boundary | $0 | No static keys; short-lived sessions |
| AWS Budgets | $0 for budget and email notifications | Monthly `$50` default; ACTUAL 20/50/100% and FORECASTED 80/100% thresholds |
| Bootstrap S3 state + DynamoDB lock table | Cents per month | SSE-S3 (no KMS CMK), on-demand DynamoDB + PITR, lifecycle noncurrent expiry 90 days, `force_destroy = false` |
| NAT Gateway (deliberately absent) | Avoided ~$32/month per AZ + data fees | No NAT by default; S3 Gateway endpoint is free |
| Interface endpoints (3 services × 2 AZs) | ≈ **$0.06/hr** while running + minimal data processing | Ephemeral only; removed by `make destroy-dev` |
| KMS CMK | ~$1/month prorated + negligible requests | 7-day lab deletion window; 365-day rotation |
| CloudTrail, GuardDuty, AWS Config, Security Hub | Small usage-based lab charges | Lab-only lifecycle; 7-day CloudTrail CloudWatch Logs retention; S3 audit bucket deleted on teardown |
| VPC Flow Logs + CloudTrail CloudWatch Logs | Minimal ingestion/storage | 7-day lab retention; production should use ≥365 days |
| Audit S3 bucket | Minimal storage for a lab session | Versioned, SSE-KMS, bucket key, abort incomplete multipart 7 days, expire noncurrent versions 90 days |

Default `$50` budget notification thresholds:

| Notification type | Threshold | Default dollar amount |
| --- | --- | --- |
| `ACTUAL` | 20% | $10 |
| `ACTUAL` | 50% | $25 |
| `ACTUAL` | 100% | $50 |
| `FORECASTED` | 80% | $40 |
| `FORECASTED` | 100% | $50 |

Email budget subscribers must confirm the AWS Budgets subscription email before alerts are delivered.

## Quickstart

### Prerequisites

- Terraform `>= 1.10.0` (tested with `1.17.3`; CI uses `1.17.3`).
- AWS CLI v2 and short-lived AWS IAM Identity Center (SSO) credentials for an admin lab role. **Do not create or use root access keys.**
- Bash (Git Bash or Linux) for Make targets and `scripts/teardown-dev.sh`.
- GitHub CLI (`gh`) authenticated as the repository owner for setting Actions variables.

### 1. Bootstrap remote state (once)

```bash
terraform -chdir=bootstrap init
terraform -chdir=bootstrap plan -out=bootstrap.tfplan
terraform -chdir=bootstrap apply bootstrap.tfplan
terraform -chdir=bootstrap output -raw backend_hcl > bootstrap.backend.hcl
```

`bootstrap.backend.hcl` is git-ignored. The bootstrap stack's own local state (`bootstrap/terraform.tfstate`) is also git-ignored; keep it on a trusted admin workstation.

### 2. Persistent foundation (OIDC + budgets)

```bash
cp live/foundation/terraform.tfvars.example live/foundation/terraform.tfvars
# Edit live/foundation/terraform.tfvars: name your own GitHub repository, replace the placeholder alert address,
# and optionally give the CI roles access to the state, with the values from
#   terraform -chdir=bootstrap output -raw state_access_policy_arn   (apply role: read and write)
#   terraform -chdir=bootstrap output -raw state_plan_policy_arn     (plan role: read and lock)
make plan-foundation
make apply-foundation
```

Wire GitHub Actions variables for the manual OIDC verification workflow:

```bash
gh variable set AWS_PLAN_ROLE_ARN --body "$(terraform -chdir=live/foundation output -raw plan_role_arn)"
gh variable set AWS_REGION --body "ap-south-1"
```

Then run **AWS OIDC Verify** from the GitHub Actions tab (`workflow_dispatch`). It fails fast if `AWS_PLAN_ROLE_ARN` is empty and prints a clean `aws sts get-caller-identity` result with the account ID masked.

### 3. Ephemeral dev lab

```bash
cp live/dev/terraform.tfvars.example live/dev/terraform.tfvars
make plan-dev
make apply-dev
```

`live/dev/terraform.tfvars` is git-ignored. The dev stack uses `force_destroy_log_buckets = true` so the audit bucket can be removed during teardown. An admin plans and applies it with a short-lived session from a workstation. CI cannot do either, on purpose: the permissions boundary leaves out actions this stack needs.

### 4. One-command teardown (mandatory after each lab session)

```bash
make destroy-dev
# equivalent: bash scripts/teardown-dev.sh
```

The script verifies `bootstrap.backend.hcl`, re-initializes `live/dev` against it, runs `terraform -chdir=live/dev destroy -auto-approve`, and asserts `terraform -chdir=live/dev state list` is empty — exiting non-zero if any resource remains. Run this before ending every lab session so interface endpoint, KMS, logging, GuardDuty, Config, and Security Hub charges stop.

## ADR Index

- [ADR-001: GitHub OIDC with Split Plan/Apply Roles vs. Static AWS Keys](docs/adr/ADR-001-github-oidc-vs-static-keys.md)
- [ADR-002: VPC Endpoints vs. NAT Gateway Cost/Security Trade-off](docs/adr/ADR-002-vpc-endpoints-cost-security-tradeoff.md)
- [ADR template](docs/adr/000-template.md)

## Repository Layout

```text
.
├── bootstrap/                         # one-time S3 + DynamoDB remote state bootstrapper
├── modules/
│   ├── budgets/                       # monthly AWS Budgets cost guardrails
│   ├── iam-oidc/                      # GitHub OIDC plan/apply roles + permissions boundary
│   ├── kms/                           # rotated platform CMK + key policy
│   ├── security-baseline/             # CloudTrail, GuardDuty, Config, Security Hub, audit bucket
│   └── vpc/                           # two-AZ zero-trust VPC with endpoints + Flow Logs
├── live/
│   ├── foundation/                    # persistent control plane
│   └── dev/                           # 100% ephemeral lab stack
├── docs/adr/                          # architecture decision records
├── scripts/teardown-dev.sh            # teardown + empty-state assertion
├── Makefile                           # fmt, validate, lint, plan/apply/destroy targets
└── .github/workflows/                 # security-and-lint, manual AWS OIDC verify
```

## Verification

The `security-and-lint` workflow runs on every pull request and push to `main`:

```text
Gitleaks        -> secret scanning
terraform fmt   -> formatting check across all directories
terraform init/validate -> every bootstrap/module/live root (backend=false)
TFLint          -> Terraform linting
Checkov         -> IaC policy scan; soft-fail disabled so failures block the check
```

Local mirrors:

```bash
terraform fmt -check -recursive
tflint --init && tflint --recursive
checkov -d . --compact
gitleaks detect --source . --verbose
```

## Security and License

Report suspected vulnerabilities privately as described in [`SECURITY.md`](SECURITY.md). Never open a public issue for a suspected vulnerability or exposed credential. This project uses no static AWS credentials and contains no real account IDs, personal email addresses, or employer-confidential data.

Licensed under the [Apache License 2.0](LICENSE).
