variable "env" {
  description = "Environment name (dev | qa | prod)"
  type        = string
}

variable "project_name" {
  description = "Project name prefix"
  type        = string
  default     = "data-platform-iac"
}

variable "noncurrent_version_retention_days" {
  description = "Days to retain non-current S3 versions per layer"
  type        = map(number)
  default = {
    bronze      = 30
    silver      = 60
    gold        = 90
    checkpoints = 14
  }
}

variable "tags" {
  description = "Common tags for all resources"
  type        = map(string)
  default     = {}
}
