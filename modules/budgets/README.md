# `budgets` Terraform Module

Reusable monthly AWS Cost budget with alert email notifications at fixed percentages of the configured limit.

## Use it

```hcl
module "budget" {
  source = "github.com/kpdagrt22/aws-zero-trust-landing-zone-tf//modules/budgets?ref=v0.1.0"

  budget_name           = "monthly-cost"
  monthly_limit_usd     = 50
  alert_email_addresses = ["you@example.com"]
}
```

<!-- BEGIN_TF_DOCS -->
## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| alert_email_addresses | Non-empty list of email addresses that receive budget notifications. Each address must confirm the AWS Budgets subscription email. | `list(string)` | n/a | yes |
| budget_name | Name of the monthly AWS Cost budget. | `string` | `"aws-zero-trust-monthly-cost"` | no |
| monthly_limit_usd | Monthly cost budget limit in USD. | `number` | `50` | no |
| tags | Additional tags applied to the budget. | `map(string)` | `{}` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| budget_arn | ARN of the monthly AWS Cost budget. |
| budget_name | Name of the monthly AWS Cost budget. |
<!-- END_TF_DOCS -->

## Notifications

Thresholds are percentages of `monthly_limit_usd`. The dollar amounts below show the default `$50` budget.

| Notification type | Threshold | Default dollar amount |
| --- | --- | --- |
| `ACTUAL` | 20% | $10 |
| `ACTUAL` | 50% | $25 |
| `ACTUAL` | 100% | $50 |
| `FORECASTED` | 80% | $40 |
| `FORECASTED` | 100% | $50 |

All notifications use comparison operator `GREATER_THAN` and threshold type `PERCENTAGE`.

## Notes

- `alert_email_addresses` has no default and must be supplied by the caller. Replace the placeholder address in `terraform.tfvars` with a monitored mailbox.
- AWS [sends a link](https://docs.aws.amazon.com/cost-management/latest/userguide/budgets-email-recipients.html) to each new address. Open it within 12 hours, signed in to the AWS account, or no notifications arrive.
- AWS Budgets has no direct charge; standard email notifications are free.
