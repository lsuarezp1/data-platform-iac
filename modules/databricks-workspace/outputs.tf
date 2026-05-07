output "workspace_url" {
  description = "Databricks workspace URL"
  value       = databricks_mws_workspaces.main.workspace_url
}

output "workspace_id" {
  description = "Databricks workspace ID"
  value       = databricks_mws_workspaces.main.workspace_id
}

output "cross_account_role_arn" {
  description = "Cross-account IAM role ARN"
  value       = aws_iam_role.cross_account.arn
}

output "cluster_policy_id" {
  description = "Databricks cost-control cluster policy ID"
  value       = databricks_cluster_policy.cost_control.id
}
