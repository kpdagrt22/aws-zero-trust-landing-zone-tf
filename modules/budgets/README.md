# `budgets` Terraform Module

Reusable monthly AWS Cost budget with alert email notifications at fixed percentages of the configured limit.

## Inputs

| Name | Type | Default | Description |
| --- | --- | --- | --- |
| `budget_name` | `string` | `"aws-zero-trust-monthly-cost"` | Name of the monthly AWS Cost budget. |
| `monthly_limit_usd` | `number` | `50` | Monthly cost limit in USD; must be greater than zero. |
| `alert_email_addresses` | `list(string)` | required | Non-empty list of notification email addresses. |
| `tags` | `map(string)` | `{}` | Additional tags applied to the budget. |

## Outputs

| Name | Description |
| --- | --- |
| `budget_name` | Name of the monthly AWS Cost budget. |
| `budget_arn` | ARN of the monthly AWS Cost budget. |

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
- Usage:

```hcl
module "budgets" {
  source = "../../modules/budgets"

  budget_name           = "aws-zero-trust-monthly-cost"
  monthly_limit_usd     = 50
  alert_email_addresses = var.alert_email_addresses
  tags = {
    Project = "aws-zero-trust-landing-zone-tf"
  }
}
```
