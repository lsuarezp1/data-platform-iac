output "vpc_id" {
  description = "VPC ID"
  value       = aws_vpc.main.id
}

output "vpc_cidr" {
  description = "VPC CIDR block"
  value       = aws_vpc.main.cidr_block
}

output "public_subnet_ids" {
  description = "List of public subnet IDs"
  value       = aws_subnet.public[*].id
}

output "private_subnet_ids" {
  description = "List of private subnet IDs"
  value       = aws_subnet.private[*].id
}

output "databricks_security_group_id" {
  description = "Security group ID for Databricks workspace nodes"
  value       = aws_security_group.databricks.id
}

output "s3_vpc_endpoint_id" {
  description = "S3 VPC Gateway Endpoint ID"
  value       = aws_vpc_endpoint.s3.id
}

output "nat_gateway_public_ip" {
  description = "Public IP of the NAT Gateway (useful for IP allowlisting)"
  value       = aws_eip.nat.public_ip
}

output "flow_log_bucket_arn" {
  description = "ARN of the VPC Flow Logs bucket"
  value       = aws_s3_bucket.flow_logs.arn
}
