variable "env" { type = string }
variable "aws_region" { type = string }
variable "project_name" { type = string; default = "data-platform-iac" }
variable "databricks_account_id" { type = string; sensitive = true }
variable "vpc_id" { type = string }
variable "private_subnet_ids" { type = list(string) }
variable "security_group_id" { type = string }
variable "max_workers" { type = number; default = 4 }
variable "allowed_node_types" {
  type    = list(string)
  default = ["i3.xlarge", "i3.2xlarge", "m5.xlarge", "m5.2xlarge"]
}
variable "tags" { type = map(string); default = {} }
