output "access_analyzer_arn" {
  value = aws_accessanalyzer_analyzer.main.arn
}

output "security_alerts_topic_arn" {
  value = var.enable_cloudwatch_alarms ? aws_sns_topic.security_alerts[0].arn : ""
}
