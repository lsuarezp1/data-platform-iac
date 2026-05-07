variable "env" { type = string }
variable "project_name" { type = string; default = "data-platform-iac" }
variable "enable_cloudwatch_alarms" { type = bool; default = false }
variable "alert_email" { type = string; default = "" }
variable "alarm_sns_topic_arns" { type = list(string); default = [] }
variable "tags" { type = map(string); default = {} }
