output "security_group_id" {
  description = "ALB security group. The ECS module adds its egress rule to each service."
  value       = aws_security_group.alb.id
}

output "dns_name" {
  value = aws_lb.this.dns_name
}

output "arn_suffix" {
  description = "Used as the LoadBalancer dimension in CloudWatch alarms."
  value       = aws_lb.this.arn_suffix
}

output "https_listener_arn" {
  value = aws_lb_listener.https.arn
}

output "target_group_arns" {
  description = "Target group ARN per service."
  value       = { for k, tg in aws_lb_target_group.service : k => tg.arn }
}

output "target_group_arn_suffixes" {
  description = "Used as the TargetGroup dimension in CloudWatch alarms."
  value       = { for k, tg in aws_lb_target_group.service : k => tg.arn_suffix }
}

output "certificate_arn" {
  value = aws_acm_certificate_validation.this.certificate_arn
}
