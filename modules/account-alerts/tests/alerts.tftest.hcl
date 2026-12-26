# Checks that every rule is in every region, and that its events reach the topic.
# tests/events checks what the rules match. Both run without an AWS account.

provider "aws" {
  region                      = "ap-south-1"
  access_key                  = "test"
  secret_key                  = "test"
  skip_credentials_validation = true
  skip_metadata_api_check     = true
  skip_requesting_account_id  = true
}

override_data {
  target = data.aws_caller_identity.current
  values = { account_id = "111122223333" }
}

override_resource {
  target          = aws_sns_topic.alerts
  override_during = plan
  values          = { arn = "arn:aws:sns:ap-south-1:111122223333:account-alerts" }
}

override_resource {
  target          = aws_iam_role.alerts
  override_during = plan
  values          = { arn = "arn:aws:iam::111122223333:role/account-alerts" }
}

variables {
  email_addresses = ["security@example.com", "oncall@example.com"]
}

run "every_alert_reaches_the_topic" {
  command = plan

  assert {
    condition = toset(keys(aws_cloudwatch_event_rule.alert)) == toset([
      "root-used", "records-changed", "access-changed", "key-changed", "bucket-opened", "threat-found", "alerts-changed",
    ])
    error_message = "One of the seven alerts is missing."
  }

  assert {
    condition = alltrue([
      for alert, target in aws_cloudwatch_event_target.alert :
      target.rule == "account-alerts-${alert}" && target.arn == aws_sns_topic.alerts.arn && target.role_arn == aws_iam_role.alerts.arn
    ])
    error_message = "Every rule must send its events to the topic, with the role that may do so."
  }

  assert {
    condition     = alltrue([for rule in aws_cloudwatch_event_rule.alert : rule.state == null || rule.state == "ENABLED"])
    error_message = "A rule is switched off."
  }

  assert {
    condition = (
      toset([for subscription in aws_sns_topic_subscription.email : subscription.endpoint]) == toset(["security@example.com", "oncall@example.com"]) &&
      alltrue([for subscription in aws_sns_topic_subscription.email : subscription.protocol == "email"])
    )
    error_message = "Every address must get the alerts."
  }
}

# Changes to IAM only show up in us-east-1, and sign-ins of the root user in one of three regions.
run "the_other_regions_pass_events_on" {
  command = plan

  assert {
    condition = toset([for rule in aws_cloudwatch_event_rule.elsewhere : "${rule.region} ${rule.name}"]) == toset([
      for pair in setproduct(["us-east-1", "us-east-2", "us-west-2"], keys(aws_cloudwatch_event_rule.alert)) :
      "${pair[0]} account-alerts-${pair[1]}"
    ])
    error_message = "Every alert must also watch the three other regions."
  }

  assert {
    condition = alltrue([
      for key, rule in aws_cloudwatch_event_rule.elsewhere :
      rule.event_pattern == aws_cloudwatch_event_rule.alert[split("/", key)[1]].event_pattern
    ])
    error_message = "A rule must look for the same everywhere. Otherwise its events get lost at home."
  }

  assert {
    condition = alltrue([
      for key, target in aws_cloudwatch_event_target.elsewhere :
      target.region == split("/", key)[0] &&
      target.arn == "arn:aws:events:ap-south-1:111122223333:event-bus/default" &&
      target.role_arn == aws_iam_role.alerts.arn
    ])
    error_message = "The other regions must send their events to the one with the topic."
  }
}

# Otherwise the rules there would send each event to themselves again.
run "home_is_not_another_region" {
  command = plan

  variables {
    other_regions = ["ap-south-1", "us-east-1"]
  }

  assert {
    condition     = toset([for rule in aws_cloudwatch_event_rule.elsewhere : rule.region]) == toset(["us-east-1"])
    error_message = "The region of the topic must not pass events on to itself."
  }
}

run "what_the_role_may_do" {
  command = plan

  assert {
    condition = [for s in data.aws_iam_policy_document.alerts.statement : "${join(",", s.actions)} ${join(",", s.resources)}"] == [
      "sns:Publish arn:aws:sns:ap-south-1:111122223333:account-alerts",
      "events:PutEvents arn:aws:events:ap-south-1:111122223333:event-bus/default",
    ]
    error_message = "The role may only write to the topic and to the event bus at home."
  }

  assert {
    condition     = one(one(data.aws_iam_policy_document.trust.statement).principals).identifiers == toset(["events.amazonaws.com"])
    error_message = "Only EventBridge may use the role."
  }
}

run "with_a_key" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:ap-south-1:111122223333:key/abc"
  }

  assert {
    condition = (
      aws_sns_topic.alerts.kms_master_key_id == "arn:aws:kms:ap-south-1:111122223333:key/abc" &&
      contains([for s in data.aws_iam_policy_document.alerts.statement : join(",", s.resources)], "arn:aws:kms:ap-south-1:111122223333:key/abc")
    )
    error_message = "Without rights for the key, the alerts would get lost."
  }
}

run "wildcards_are_refused" {
  command = plan

  variables {
    expected_role_arns = ["arn:aws:iam::111122223333:role/*"]
  }

  expect_failures = [var.expected_role_arns]
}
