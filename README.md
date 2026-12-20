# AWS Zero-Trust Landing Zone

![Terraform](https://img.shields.io/badge/Terraform-1.17.3-844FBA?logo=terraform&logoColor=white)
![AWS](https://img.shields.io/badge/AWS-Zero--Trust%20Landing%20Zone-FF9900?logo=amazonwebservices&logoColor=white)
![OIDC only](https://img.shields.io/badge/AWS%20credentials-OIDC%20only-2EA44F)
![License](https://img.shields.io/badge/License-Apache%202.0-blue.svg)
![Security and Lint](https://github.com/kpdagrt22/aws-zero-trust-landing-zone-tf/actions/workflows/security-and-lint.yml/badge.svg?branch=main)

![Roadmap: Governance](https://img.shields.io/badge/roadmap-governance%20baseline-2EA44F)
![Roadmap: Terraform core](https://img.shields.io/badge/roadmap-terraform%20core%20next-FBCA04)
![Roadmap: Security hardening](https://img.shields.io/badge/roadmap-security%20hardening%20planned-orange)
![Roadmap: Cost guardrails](https://img.shields.io/badge/roadmap-cost%20guardrails%20planned-orange)

A modular, review-gated AWS security landing zone built with Terraform, designed around short-lived GitHub Actions OIDC credentials, private-by-default networking, customer-managed encryption keys, continuous detection, and explicit cost guardrails.

## Executive Overview

This repository is the control plane for a repeatable zero-trust AWS foundation. It is intended for platform and security engineers who need an auditable baseline that can be composed across environments without long-lived cloud credentials or implicit trust.

The design is guided by four outcomes:

- **No standing credentials** — GitHub Actions federates into AWS through OIDC and assumes tightly scoped roles with short-lived sessions.
- **Private by default** — workloads reach AWS services through VPC endpoints; public ingress and unrestricted egress are exceptions that require review.
- **Evidence by default** — CloudTrail, GuardDuty, Security Hub, and centralized logging make security posture observable.
- **Cost as a security property** — every cost-bearing module must define budgets, TTL behavior, and a deterministic teardown path.

> **Current status — governance and security baseline (Phase 0).** This commit contains repository governance, security policy, CI enforcement, and architecture documentation. The Terraform modules described below are the committed target architecture and will be delivered through reviewed pull requests. **No AWS resources are provisioned by this commit.**

## Architecture Summary

```mermaid
flowchart LR
    PR["Pull request"] --> CI["security-and-lint<br/>Gitleaks · Terraform fmt · TFLint · Checkov"]
    CI -->|"Merge to main"| OIDC["GitHub OIDC<br/>short-lived token"]
    OIDC --> STS["AWS STS<br/>repo and ref scoped role"]
    STS --> TF["Terraform plan / apply"]

    subgraph LZ["Zero-trust landing zone (target state)"]
        direction TB
        NET["Private network<br/>VPC · private subnets · VPC endpoints"]
        KMS["Encryption<br/>KMS CMKs · rotation · key policies"]
        DET["Audit and detection<br/>CloudTrail · GuardDuty · Security Hub"]
        BASE["Hardened baselines<br/>S3 · IAM · logging"]
        COST["Cost guardrails<br/>Budgets · TTL · teardown"]
    end

    TF --> NET
    TF --> KMS
    TF --> DET
    TF --> BASE
    TF --> COST
```

### Target Module Map

The landing zone will be composed from small, independently consumable modules. Module paths and interfaces will be introduced through reviewed pull requests and recorded in ADRs where decisions are significant.

| Target module | Responsibility | Primary zero-trust control |
| --- | --- | --- |
| `identity-oidc` | GitHub OIDC provider, repository/ref-scoped IAM roles, permission boundaries | Short-lived, least-privilege CI identity |
| `network-baseline` | VPC, private subnets, route tables, VPC endpoints, egress policy | No implicit public network path |
| `kms-baseline` | Customer-managed keys, rotation, least-privilege key policies | Data protection with explicit key authorization |
| `audit-detection` | CloudTrail, GuardDuty, Security Hub, centralized log retention | Continuous visibility and threat detection |
| `secure-storage` | Hardened S3 and logging buckets with TLS/public-access enforcement | Encrypted, non-public data stores |
| `cost-guardrails` | Budgets, TTL tags, expiry scheduling, teardown controls | Spend limits and ephemeral environments by default |

## Security Controls

| Control | Target implementation | Status |
| --- | --- | --- |
| Change control | Pull requests required on `main`; `security-and-lint` must pass; force pushes and deletions blocked | Active |
| Secret scanning | GitHub secret scanning, push protection, and Gitleaks in CI | Active |
| IaC quality gate | `terraform fmt -check -recursive`, TFLint, and Checkov with soft-fail disabled | Active in CI |
| Vulnerability disclosure | Private GitHub Security Advisories process in [`SECURITY.md`](SECURITY.md) | Active |
| State hygiene | Terraform state, plans, variable files, and override files are git-ignored | Active; remote encrypted backend planned |
| Zero static AWS credentials | GitHub OIDC federation to short-lived STS sessions; no AWS keys in code or GitHub secrets | OIDC role module on roadmap |
| Least-privilege IAM | Per-module roles and policies, permission boundaries, explicit trust conditions | Roadmap |
| Encryption | KMS CMKs with rotation and least-privilege key policies; TLS-only storage | Roadmap |
| Private networking | Private subnets, VPC endpoints, restricted egress, no public management ingress | Roadmap |
| Audit and detection | CloudTrail, GuardDuty, Security Hub, and central log retention | Roadmap |
| Cost guardrails | AWS Budgets, TTL tagging, expiry automation, deterministic teardown | Policy active; automation on roadmap |

## Cost-Control Guarantee

The repository treats AWS spend as a security property. The following rules are a design contract for every module contributed to this project:

1. **No automatic apply.** CI only runs security and lint checks; no workflow applies Terraform to an AWS account.
2. **No expensive defaults.** Modules must avoid always-on cost sinks such as NAT Gateways or oversized instances unless explicitly justified in the pull request.
3. **Budgets and TTL before resources.** Cost-bearing changes must include AWS Budgets thresholds and TTL/expiry controls.
4. **Mandatory tagging.** Cost-bearing resources must support `Owner`, `CostCenter`, `TTL`, and `ManagedBy` tags so spend and cleanup can be traced.
5. **Deterministic teardown.** Every deployable example must document and test `terraform destroy`, and ephemeral environments must expire automatically.

At this commit, the repository provisions **zero AWS resources**, so ongoing AWS spend from this repository is **$0**.

## Roadmap

- [x] **Phase 0 — Governance baseline:** Apache-2.0 license, security policy, CODEOWNERS, PR/issue templates, ADR template, CI security gate, branch protection, and labels.
- [ ] **Phase 1 — Terraform foundation:** provider/version constraints, encrypted remote state with locking, module conventions, and OIDC bootstrap.
- [ ] **Phase 2 — Core security baseline:** KMS CMKs, private network with VPC endpoints, hardened S3/logging, CloudTrail, GuardDuty, and Security Hub.
- [ ] **Phase 3 — Cost guardrails:** budgets, TTL tagging, expiry automation, and teardown runbooks.
- [ ] **Phase 4 — Validation:** Terraform tests, example stacks, policy-as-code coverage, and operational runbooks.

## Repository Layout

```text
.
├── .github/
│   ├── ISSUE_TEMPLATE/
│   │   └── architecture-task.md
│   ├── PULL_REQUEST_TEMPLATE.md
│   └── workflows/
│       └── security-and-lint.yml
├── CODEOWNERS
├── LICENSE
├── README.md
├── SECURITY.md
├── .gitignore
└── docs/
    └── adr/
        └── 000-template.md
```

## Verification

The `security-and-lint` workflow runs on every pull request and push to `main`:

```text
Gitleaks        → secret scanning
terraform fmt   → formatting check across all directories
TFLint          → Terraform linting
Checkov         → IaC policy scan; soft-fail disabled so failures block the check
```

Local checks mirror the CI gate:

```bash
terraform fmt -check -recursive
tflint --init && tflint --recursive
checkov -d . --framework terraform --soft-fail=false
```

## Security

Please report vulnerabilities privately as described in [`SECURITY.md`](SECURITY.md). Never open a public issue for a suspected vulnerability or exposed credential. This project uses no static AWS credentials.

## License

Licensed under the [Apache License 2.0](LICENSE).
