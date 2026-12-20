## Summary

<!-- Describe what changed and why. Keep it focused on one logical change. -->

## Linked Issue

<!-- Use a closing keyword where applicable, for example: Closes #123 -->

Closes #

## Security & Cost Impact

<!-- Explain how this change affects the zero-trust posture and AWS spend. State "None" only when genuinely not applicable. -->

- **Security impact:**
- **Cost impact (resources created, estimated spend, teardown):**
- **New AWS account IDs, ARNs, or external dependencies:**

- [ ] No secrets, static AWS credentials, personal account IDs, or employer-confidential data are included.
- [ ] IAM, OIDC, network, encryption, logging, or detection changes are explained above.
- [ ] Cost-bearing resources include budget/TTL guardrails and a documented teardown path.
- [ ] `terraform plan` was reviewed (if applicable); no unexpected destroys or replacements are included.

## Verification Output

<!-- Paste relevant command output or link to the passing workflow run. -->

```text
# Example:
# terraform fmt -check -recursive
# tflint --recursive
# checkov -d . --framework terraform
```

## Checklist

- [ ] The pull request targets `main` and links the relevant issue.
- [ ] The required `security-and-lint` check passes.
- [ ] Documentation and an ADR are updated when an architectural decision changes.
- [ ] Rollback, teardown, and upgrade considerations are captured.
- [ ] Commits contain no employer-related or environment-specific files.
