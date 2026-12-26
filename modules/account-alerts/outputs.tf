output "topic_arn" {
  description = "The SNS topic that all alerts go to. Subscribe more to it, for example a phone number or a queue."
  value       = aws_sns_topic.alerts.arn
}

output "rule_names" {
  description = "Names of the rules. They are the same in every region that is watched."
  value       = [for rule in aws_cloudwatch_event_rule.alert : rule.name]
}
