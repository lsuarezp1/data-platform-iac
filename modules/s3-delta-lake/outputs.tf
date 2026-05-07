output "bucket_names" {
  description = "Map of medallion layer to S3 bucket name"
  value       = { for k, v in aws_s3_bucket.medallion : k => v.id }
}

output "bucket_arns" {
  description = "Map of medallion layer to S3 bucket ARN"
  value       = { for k, v in aws_s3_bucket.medallion : k => v.arn }
}

output "databricks_instance_profile_arn" {
  description = "ARN of the Databricks EC2 instance profile"
  value       = aws_iam_instance_profile.databricks.arn
}

output "databricks_iam_role_arn" {
  description = "ARN of the Databricks S3 IAM role"
  value       = aws_iam_role.databricks_s3.arn
}
