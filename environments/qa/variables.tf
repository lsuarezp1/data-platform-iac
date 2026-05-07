variable "aws_region"               { type = string; default = "us-east-1" }
variable "vpc_cidr"                  { type = string }
variable "alert_email"               { type = string; default = "" }
variable "databricks_account_id"    { type = string; sensitive = true }
variable "databricks_client_id"     { type = string; sensitive = true }
variable "databricks_client_secret" { type = string; sensitive = true }
