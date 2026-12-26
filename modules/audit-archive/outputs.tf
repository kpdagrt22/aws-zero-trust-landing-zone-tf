output "bucket_name" {
  description = "Name of the bucket with the records."
  value       = aws_s3_bucket.archive.id
}

output "bucket_arn" {
  description = "ARN of the bucket with the records."
  value       = aws_s3_bucket.archive.arn
}

output "writer_role_arn" {
  description = "Role that adds records and can do nothing else."
  value       = aws_iam_role.writer.arn
}

output "reader_role_arn" {
  description = "Role that reads records and can do nothing else."
  value       = aws_iam_role.reader.arn
}
