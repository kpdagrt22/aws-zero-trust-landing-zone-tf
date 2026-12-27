output "state_bucket_name" {
  description = "Name of the S3 bucket that stores Terraform remote state."
  value       = aws_s3_bucket.state.bucket
}

output "state_bucket_arn" {
  description = "ARN of the S3 bucket that stores Terraform remote state."
  value       = aws_s3_bucket.state.arn
}

output "state_access_policy_arn" {
  description = "ARN of the IAM policy that may read and write the Terraform remote state. For the apply role."
  value       = aws_iam_policy.state_access.arn
}

output "state_plan_policy_arn" {
  description = "ARN of the IAM policy that may read the Terraform remote state and take the lock. For the plan role."
  value       = aws_iam_policy.state_plan.arn
}

output "backend_hcl" {
  description = "Backend settings for the other stacks. Each stack adds a key of its own that begins with state/."
  value = join("\n", concat(
    [
      "bucket       = \"${aws_s3_bucket.state.bucket}\"",
      "region       = \"${var.aws_region}\"",
      "encrypt      = true",
      "use_lockfile = true",
    ],
    # Terraform then takes both locks, so nobody is left out while you move.
    [for table in aws_dynamodb_table.lock : "dynamodb_table = \"${table.name}\""],
    [""],
  ))
}
