output "vpc_id" {
  value = module.network.vpc_id
}

output "public_subnet_ids" {
  value = module.network.public_subnet_ids
}

output "private_subnet_ids" {
  value = module.network.private_subnet_ids
}

output "database_subnet_ids" {
  value = module.network.database_subnet_ids
}

output "db_endpoint" {
  value = module.rds.endpoint_address
}

output "db_secret_arn" {
  description = "ARN of the RDS-managed password secret (an ARN, not the secret itself)."
  value       = module.rds.master_user_secret_arn
}

output "django_secret_key_arn" {
  value = aws_secretsmanager_secret.django_secret_key.arn
}

output "app_url" {
  value = "https://${var.domain_name}"
}

output "alb_dns_name" {
  value = module.alb.dns_name
}

output "ecs_cluster_name" {
  value = aws_ecs_cluster.this.name
}

output "ecs_service_names" {
  value = {
    "orders-api" = module.orders_api.service_name
    "notify-svc" = module.notify_svc.service_name
  }
}

output "alerts_topic_arn" {
  value = module.monitoring.sns_topic_arn
}
