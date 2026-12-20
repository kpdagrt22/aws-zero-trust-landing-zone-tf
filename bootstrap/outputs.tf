output "state_bucket_name" {
  description = "Name of the S3 bucket that stores Terraform remote state."
  value       = aws_s3_bucket.state.bucket
}

output "state_bucket_arn" {
  description = "ARN of the S3 bucket that stores Terraform remote state."
  value       = aws_s3_bucket.state.arn
}

output "dynamodb_table_name" {
  description = "Name of the DynamoDB table used for Terraform state locking."
  value       = aws_dynamodb_table.lock.name
}

output "dynamodb_table_arn" {
  description = "ARN of the DynamoDB table used for Terraform state locking."
  value       = aws_dynamodb_table.lock.arn
}

output "state_access_policy_arn" {
  description = "ARN of the least-privilege IAM policy for Terraform remote state access."
  value       = aws_iam_policy.state_access.arn
}

output "backend_hcl" {
  description = "Rendered backend.hcl snippet for downstream Terraform stacks. Add a stack-unique key beginning with state/."
  value       = <<-EOT
    bucket         = "${aws_s3_bucket.state.bucket}"
    region         = "${var.aws_region}"
    dynamodb_table = "${aws_dynamodb_table.lock.name}"
    encrypt        = true
    # key = "state/<stack>/terraform.tfstate"
  EOT
}
