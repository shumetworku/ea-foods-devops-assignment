output "sns_topic_arn" {
  value = aws_sns_topic.alerts.arn
}

output "error_rate_alarm_names" {
  description = "Service key => 5xx-rate alarm name (used as the ECS rollback trigger)."
  value       = { for k, a in aws_cloudwatch_metric_alarm.error_rate : k => a.alarm_name }
}
