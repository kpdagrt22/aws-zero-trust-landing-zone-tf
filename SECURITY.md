# Security Policy

## Supported Versions

This repository is under active development. Security fixes are applied to the latest commit on `main`; older commits and downstream forks are not supported.

| Version | Supported |
| --- | --- |
| `main` (latest) | :white_check_mark: |
| Older commits / forks | :x: |

## Reporting a Vulnerability

**Do not open a public issue, discussion, or pull request for suspected vulnerabilities.**

Report privately through GitHub Private Vulnerability Reporting:

1. Open the repository's **Security** tab and select **Report a vulnerability**:
   <https://github.com/kpdagrt22/aws-zero-trust-landing-zone-tf/security/advisories/new>
2. Include the affected file or module, reproduction steps or proof of concept, potential impact, and any suggested remediation.

Please redact secrets, AWS account IDs, account-specific ARNs, access keys, session tokens, and customer data. If a credential may have been exposed, revoke or rotate it immediately before sharing details.

### What to Expect

- Acknowledgement within **3 business days**.
- Initial triage and severity assessment within **7 business days**.
- Coordinated disclosure after a fix or mitigation is available. We will credit reporters who wish to be acknowledged.
- No bug bounty or monetary compensation is currently offered.

## Scope

**In scope:** Terraform modules, CI workflows, IAM policies and trust policies, OIDC configuration, scripts, and documentation maintained in this repository.

**Out of scope:** Vulnerabilities in AWS, GitHub, or other third-party services; findings that require compromised credentials or prior account access; social engineering; and denial-of-service testing against real accounts.

## Zero Static Credentials

This project is designed to operate with **zero long-lived AWS static credentials**:

- GitHub Actions authenticates to AWS through GitHub OIDC federation to assume short-lived IAM roles. No `AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY`, or `AWS_SESSION_TOKEN` values are stored in GitHub secrets, source code, or documentation.
- Terraform code, state, and module examples must not contain hard-coded access keys, secrets, or account-specific credentials.
- Local workflows must use short-lived credentials (for example, IAM Identity Center / `aws sso login` or role assumption). `.env` and `*.tfvars` files are git-ignored and must never be committed.
- GitHub secret scanning, push protection, and Gitleaks in CI guard against accidental credential commits.

If you discover a static credential or other secret in this repository or its history, treat it as compromised and report it privately using the process above.
