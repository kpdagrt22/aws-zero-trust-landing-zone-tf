# ADR-001: GitHub OIDC with Split Plan/Apply Roles vs. Static AWS Keys

- **Status:** Proposed (to become Accepted on merge)
- **Date:** 2026-12-20
- **Deciders:** @kpdagrt22
- **Technical story:** PR #2 (`feat/iam-oidc`)
- **Supersedes:** N/A

## Context

The landing zone needs CI/CD access to AWS so pull requests can run Terraform plans and reviewed changes on `main` can apply infrastructure. The repository is public and follows a zero-static-credential guardrail: no long-lived AWS access keys may be stored in GitHub secrets, source code, Terraform state, or developer environments.

The bootstrap stack from PR #1 creates the S3 remote-state bucket, DynamoDB lock table, and a least-privilege state-access policy. A CI/CD identity layer must consume that policy without granting every workflow full account control.

## Decision Drivers

- Zero long-lived AWS credentials in GitHub, source code, or operator laptops.
- Pull-request plans must be read-only and unable to mutate infrastructure.
- Apply permissions must be usable only from the protected default branch.
- CI roles must be unable to disable audit, detection, or encryption guardrails or take over account/billing/organization settings.
- The module must be reusable by future stacks and ready for a multi-account AWS Organizations design.

## Considered Options

1. GitHub Actions OIDC federation with split plan and apply roles, both capped by a shared permissions boundary.
2. Static IAM user access keys stored as GitHub encrypted secrets.
3. A single administrator role shared by pull requests and main-branch applies.
4. IAM Roles Anywhere as the GitHub Actions federation mechanism.

### Alternatives Rejected

- **Static IAM user access keys:** Rejected because long-lived secrets are copied into GitHub, are hard to rotate, are frequently leaked in logs or forks, and violate the repository guardrail. Key creation is explicitly denied by the boundary.
- **Single admin role for PRs:** Rejected because any pull request workflow, including one influenced by an untrusted change, could obtain account-wide credentials. Plan and apply must be separate principals with distinct trust and permissions.
- **IAM Roles Anywhere:** Designed for non-AWS workloads using X.509 certificates and a trust anchor; GitHub Actions already issues native OIDC tokens that AWS STS accepts directly. Adding Roles Anywhere introduces unnecessary PKI and operational overhead.

## Decision

Chosen option: **Option 1 — GitHub Actions OIDC with split least-privilege plan/apply roles and a shared permissions boundary.**

- Create or reuse the GitHub Actions OIDC provider for `https://token.actions.githubusercontent.com` with audience `sts.amazonaws.com`. Omit `thumbprint_list`; in `hashicorp/aws` `6.75.0` it is optional and computed, and AWS natively trusts GitHub's root CA.
- **Plan role (`github-actions-tf-plan`):** trust requires `StringEquals` on `aud = sts.amazonaws.com` and `StringLike` on `sub = repo:<org>/<repo>:*`; attaches AWS-managed `ReadOnlyAccess` plus an optional policy that may read the state and take the lock, both capped by the boundary. Until 25 Dec 2026 it got the policy of the apply role, so every branch could have overwritten or deleted the state.
- **Apply role (`github-actions-tf-apply`):** trust requires `StringEquals` on **both** `aud = sts.amazonaws.com` and `sub = repo:<org>/<repo>:ref:refs/heads/main`; attaches only the optional read-write state policy now, with workload/infrastructure policies attached modularly in `live/` stacks.
- **Permissions boundary (`github-actions-tf-permissions-boundary`):** attached to both roles. It uses explicit allowlists without `Action: "*"`, scoped resource ARNs, `aws:RequestedRegion` for account-level regional actions, and `aws:PrincipalAccount` for global/account-level actions (Budgets, IAM read-only, STS) that route to `us-east-1`. Explicit denies block account/billing/organization takeover, static IAM user/key creation, and disabling or deleting CloudTrail, GuardDuty, Security Hub, or KMS keys. Since 25 Dec 2026 they also block changes to trail settings, the AWS Config recorder, KMS key policies, log groups, and the audit bucket. Before that, a CI role with a matching identity policy could have stopped the recording or deleted the logs.
- Both roles use `max_session_duration` within `3600`–`43200` seconds and no IAM users or access keys are created.

## Threat Model

- **Fork PR abuse:** A workflow from a fork or branch cannot assume the apply role because its `sub` is not the exact `ref:refs/heads/main` claim. It may only assume the read-only plan role, whose `ReadOnlyAccess` is intersected with the boundary and which holds no write-capable permissions beyond the state lock. Fork workflows receive no repository secrets.
- **Overly broad `sub` wildcards:** Values such as `repo:org/*`, `repo:*`, or reliance on `StringLike` for the apply role are rejected. The plan role wildcard is fixed after `repo:<org>/<repo>:` and cannot match another repository; the apply role uses `StringEquals` with no wildcard.
- **Claim ordering and unsafe claims:** Trust policies use `aud` and repo-scoped `sub` conditions in that order. They do not trust `workflow`, `environment`, `pull_request`, or other abusable first claims in place of the repository identity.
- **Privilege escalation via CI apply:** The boundary omits `iam:Create*`/`iam:Put*`/`iam:Attach*`/`iam:PassRole` permissions, denies static IAM user/access-key creation, and explicitly denies disabling or deleting audit, detection, and KMS controls. Expanding the boundary requires a reviewed pull request.
- **Global service condition mismatch:** Applying `aws:RequestedRegion = ap-south-1` to IAM, Budgets, or STS would break because those global services route to `us-east-1`; those actions use `aws:PrincipalAccount` instead.

## Consequences

### Positive

- No long-lived AWS secrets are stored in GitHub or source control; credentials are short-lived STS sessions scoped to one repository and audience.
- Plan and apply blast radii are separated, and branch protection can gate which workflow requests the apply role.
- The permissions boundary gives a single, auditable ceiling for both CI roles and blocks disabling security controls.

### Negative / Trade-offs

- Apply role starts with only state access and boundary; each landing-zone module must add an explicit identity policy via a reviewed `live/` change.
- IAM write permissions are intentionally absent from the boundary, so OIDC role or policy changes require a reviewed boundary/bootstrap update.
- The boundary has a hard IAM managed-policy size limit (6,144 characters), so the policy uses `minified_json` and explicit allowlists must be kept focused.

### Security and Cost Impact

- **Security posture:** Strongly improved — zero static keys, exact-branch apply trust, repo-scoped plan trust, least-privilege state access, and explicit anti-tampering denies.
- **Expected AWS cost:** $0 for the OIDC provider, IAM roles, and IAM policy. STS sessions and API calls are negligible; only state bucket/DynamoDB costs from bootstrap apply.
- **Operational ownership:** Platform engineering owns trust-policy changes and boundary reviews; the repository secret `AWS_PLAN_ROLE_ARN` and the variable `AWS_REGION` drive the manual OIDC verification workflow.

## Upgrade Path

1. Replace the repo-scoped plan subject with GitHub Environment or reusable-workflow subject claims if plans later require environment approvals, keeping `StringEquals` where possible.
2. Expand apply permissions per module in `live/dev/` through reviewed pull requests; modify the boundary only when a new service or action is genuinely required.
3. Add workload roles and policies as separate modules, keeping the CI apply role as a deployment principal rather than a general administrator.
4. Flip this ADR to **Accepted** when PR #2 merges; supersede it with a new ADR if federation moves to a central CI/CD account.

### Multi-Account Upgrade Path

Move CI/CD into a dedicated central account within AWS Organizations:

- The central GitHub OIDC plan/apply roles assume spoke-account deployment roles via `sts:AssumeRole` using short-lived role chaining.
- Spoke role trust policies require the central role ARN plus `aws:PrincipalOrgID` conditions and deny outside the organization.
- Keep per-account Terraform state in each spoke account (or a central state account with bucket policies scoped by account/prefix), and reuse the same permissions-boundary pattern per spoke account.
- Do not create static IAM users for spoke access; preserve the no-static-key guarantee across accounts.

## Links

- [ADR template](000-template.md)
- PR #1 (`feat/state-bootstrap`): bootstrap state bucket, lock table, and state-access policy
- PR #2 (`feat/iam-oidc`): this module and manual OIDC verification workflow
