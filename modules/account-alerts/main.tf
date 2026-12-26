data "aws_partition" "current" {}
data "aws_caller_identity" "current" {}
data "aws_region" "current" {}

locals {
  home     = data.aws_region.current.region
  home_bus = "arn:${data.aws_partition.current.partition}:events:${local.home}:${data.aws_caller_identity.current.account_id}:event-bus/default"

  # The same rules in the other regions only pass the event on to this one, so that
  # there is one topic, and one email to confirm.
  elsewhere = {
    for pair in setproduct(setsubtract(var.other_regions, [local.home]), keys(local.patterns)) :
    "${pair[0]}/${pair[1]}" => { region = pair[0], alert = pair[1] }
  }
}

resource "aws_sns_topic" "alerts" {
  #checkov:skip=CKV_AWS_26:With a key of its own, disabling that key would also stop the alert about it. Set kms_key_arn if your rules ask for one.
  name              = var.name
  display_name      = "AWS account alerts"
  kms_master_key_id = var.kms_key_arn
  tags              = var.tags
}

resource "aws_sns_topic_subscription" "email" {
  for_each = var.email_addresses

  topic_arn = aws_sns_topic.alerts.arn
  protocol  = "email"
  endpoint  = each.value
}

resource "aws_cloudwatch_event_rule" "alert" {
  for_each = local.patterns

  name          = "${var.name}-${each.key}"
  description   = local.titles[each.key]
  event_pattern = jsonencode(each.value)
  tags          = var.tags
}

resource "aws_cloudwatch_event_target" "alert" {
  for_each = local.patterns

  rule      = aws_cloudwatch_event_rule.alert[each.key].name
  target_id = "email"
  arn       = aws_sns_topic.alerts.arn
  role_arn  = aws_iam_role.alerts.arn

  input_transformer {
    input_paths    = local.messages[each.key].paths
    input_template = join("\n", [for line in local.messages[each.key].lines : "\"${line}\""])
  }
}

resource "aws_cloudwatch_event_rule" "elsewhere" {
  for_each = local.elsewhere

  region        = each.value.region
  name          = "${var.name}-${each.value.alert}"
  description   = "${local.titles[each.value.alert]} Passes the event on to ${local.home}."
  event_pattern = jsonencode(local.patterns[each.value.alert])
  tags          = var.tags
}

resource "aws_cloudwatch_event_target" "elsewhere" {
  for_each = local.elsewhere

  region    = each.value.region
  rule      = aws_cloudwatch_event_rule.elsewhere[each.key].name
  target_id = "home"
  arn       = local.home_bus
  role_arn  = aws_iam_role.alerts.arn
}

data "aws_iam_policy_document" "trust" {
  statement {
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["events.amazonaws.com"]
    }
  }
}

data "aws_iam_policy_document" "alerts" {
  statement {
    sid       = "SendAlerts"
    actions   = ["sns:Publish"]
    resources = [aws_sns_topic.alerts.arn]
  }

  statement {
    sid       = "PassEventsOn"
    actions   = ["events:PutEvents"]
    resources = [local.home_bus]
  }

  dynamic "statement" {
    for_each = var.kms_key_arn == null ? [] : [var.kms_key_arn]

    content {
      sid       = "Encrypt"
      actions   = ["kms:Decrypt", "kms:GenerateDataKey"]
      resources = [statement.value]
    }
  }
}

resource "aws_iam_role" "alerts" {
  name               = var.name
  description        = "Lets the alert rules send emails and pass events on to one region."
  assume_role_policy = data.aws_iam_policy_document.trust.json
  tags               = var.tags
}

resource "aws_iam_role_policy" "alerts" {
  name   = "send-alerts"
  role   = aws_iam_role.alerts.id
  policy = data.aws_iam_policy_document.alerts.json
}
