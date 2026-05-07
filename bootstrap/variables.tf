variable "aws_region" {
  description = "AWS region for the remote state backend"
  type        = string
  default     = "us-east-1"
}

variable "project_name" {
  description = "Project name prefix for all resources"
  type        = string
  default     = "data-platform-iac"
}

variable "owner" {
  description = "Owner tag value for cost allocation"
  type        = string
  default     = "lsuarezp1"
}
