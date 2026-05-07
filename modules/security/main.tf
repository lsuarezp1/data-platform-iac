###############################################################################
# MODULE: security
# Covers: IAM Access Analyzer (FREE), IAM Account Password Policy,
#         IAM MFA enforcement SCP concept (SCP requires AWS Organizations — cost table)
###############################################################################

terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

###############################################################################
# IAM Access Analyzer  (Exam topic: Access Analyzer — detect unintended access)
# FREE — analyzes resource policies to flag external access
###############################################################################
resource "aws_accessanalyzer_analyzer" "main" {
  analyzer_name = "${var.project_name}-${var.env}-analyzer"
  type          = "ACCOUNT" # ACCOUNT scope = free; ORGANIZATION requires AWS Orgs

  tags = merge(var.tags, { Name = "${var.env}-access-analyzer" })
}

###############################################################################
# IAM Account Password Policy  (Exam topic: IAM password policies)
# Applied account-wide — no cost
###############################################################################
resource "aws_iam_account_password_policy" "main" {
  count = var.env == "prod" ? 1 : 0 # Only enforce at account level once (prod run)

  minimum_password_length        = 14
  require_uppercase_characters   = true
  require_lowercase_characters   = true
  require_numbers                = true
  require_symbols                = true
  allow_users_to_change_password = true
  max_password_age               = 90   # Exam topic: password rotation
  password_reuse_prevention      = 12   # Last 12 passwords
  hard_expiry                    = false
}

###############################################################################
# CloudWatch Alarm — Root account usage  (Exam topic: CloudWatch Alarms)
# Exam best practice: alert when root account is used
# NOTE: Requires CloudTrail to be enabled — if skipping CloudTrail see cost table
###############################################################################
resource "aws_cloudwatch_metric_alarm" "root_usage" {
  count = var.enable_cloudwatch_alarms ? 1 : 0

  alarm_name          = "${var.env}-root-account-usage"
  comparison_operator = "GreaterThanOrEqualToThreshold"
  evaluation_periods  = 1
  metric_name         = "RootAccountUsage" # Custom metric from CloudTrail filter
  namespace           = "CloudTrailMetrics"
  period              = 300
  statistic           = "Sum"
  threshold           = 1
  alarm_description   = "Alert when root account is used"
  alarm_actions       = var.alarm_sns_topic_arns
  treat_missing_data  = "notBreaching"

  tags = var.tags
}

###############################################################################
# SNS Topic for Security Alerts  (Exam topic: SNS — event-driven notifications)
###############################################################################
resource "aws_sns_topic" "security_alerts" {
  count = var.enable_cloudwatch_alarms ? 1 : 0
  name  = "${var.project_name}-${var.env}-security-alerts"
  tags  = merge(var.tags, { Name = "${var.env}-security-alerts" })
}

resource "aws_sns_topic_subscription" "security_alerts_email" {
  count     = var.enable_cloudwatch_alarms && var.alert_email != "" ? 1 : 0
  topic_arn = aws_sns_topic.security_alerts[0].arn
  protocol  = "email"
  endpoint  = var.alert_email
}
