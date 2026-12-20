output "vpc_id" {
  description = "ID of the landing-zone VPC."
  value       = aws_vpc.main.id
}

output "vpc_arn" {
  description = "ARN of the landing-zone VPC."
  value       = aws_vpc.main.arn
}

output "vpc_cidr_block" {
  description = "IPv4 CIDR block of the landing-zone VPC."
  value       = aws_vpc.main.cidr_block
}

output "public_subnet_ids" {
  description = "IDs of the two public subnets (public IP auto-assignment disabled)."
  value       = aws_subnet.public[*].id
}

output "private_subnet_ids" {
  description = "IDs of the two private subnets with no NAT or internet route."
  value       = aws_subnet.private[*].id
}

output "s3_endpoint_id" {
  description = "ID of the S3 Gateway VPC endpoint attached to the private route tables."
  value       = aws_vpc_endpoint.s3.id
}

output "interface_endpoint_ids" {
  description = "Map of interface service name to VPC endpoint ID."
  value       = { for service, endpoint in aws_vpc_endpoint.interface : service => endpoint.id }
}

output "flow_log_group_arn" {
  description = "ARN of the KMS-encrypted CloudWatch log group receiving VPC Flow Logs."
  value       = aws_cloudwatch_log_group.flow_logs.arn
}
