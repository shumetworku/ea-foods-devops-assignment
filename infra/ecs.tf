resource "aws_ecs_cluster" "this" {
  name = local.name

  setting {
    name  = "containerInsights"
    value = var.container_insights ? "enabled" : "disabled"
  }
}

module "orders_api" {
  source = "./modules/ecs-service"

  name                  = local.name
  service_name          = "orders-api"
  region                = var.region
  cluster_arn           = aws_ecs_cluster.this.arn
  cluster_name          = aws_ecs_cluster.this.name
  vpc_id                = module.network.vpc_id
  private_subnet_ids    = module.network.private_subnet_ids
  alb_security_group_id = module.alb.security_group_id
  target_group_arn      = module.alb.target_group_arns["orders-api"]
  container_port        = local.services["orders-api"].port
  ecr_repository_url    = local.ecr_repository_urls["orders-api"]
  ecr_repository_arn    = local.ecr_repository_arns["orders-api"]
  image_tag             = var.initial_image_tag
  cpu                   = var.task_cpu
  memory                = var.task_memory
  desired_count         = var.desired_count
  min_capacity          = var.min_capacity
  max_capacity          = var.max_capacity
  log_retention_days    = var.log_retention_days

  environment = {
    ALLOWED_HOSTS = var.domain_name
    DJANGO_DEBUG  = "false"
    LOG_LEVEL     = "INFO"
    DB_HOST       = module.rds.endpoint_address
    DB_PORT       = tostring(module.rds.port)
    DB_NAME       = module.rds.db_name
    DB_USER       = module.rds.username
    DB_SSL_CA     = "/etc/ssl/certs/rds-global-bundle.pem"
  }

  # Injected by ECS at task start from Secrets Manager: never in the task
  # definition, Terraform code or state.
  secrets = {
    DB_PASSWORD = {
      secret_arn = module.rds.master_user_secret_arn
      json_key   = "password"
    }
    DJANGO_SECRET_KEY = {
      secret_arn = aws_secretsmanager_secret.django_secret_key.arn
    }
  }

  migrate_command = ["python", "manage.py", "migrate", "--noinput"]

  # A deployment that pushes the 5xx rate over the threshold rolls back automatically.
  rollback_alarm_names = [module.monitoring.error_rate_alarm_names["orders-api"]]

  # The target group must be attached to a listener before a service can use it.
  depends_on = [module.alb]
}

module "notify_svc" {
  source = "./modules/ecs-service"

  name                  = local.name
  service_name          = "notify-svc"
  region                = var.region
  cluster_arn           = aws_ecs_cluster.this.arn
  cluster_name          = aws_ecs_cluster.this.name
  vpc_id                = module.network.vpc_id
  private_subnet_ids    = module.network.private_subnet_ids
  alb_security_group_id = module.alb.security_group_id
  target_group_arn      = module.alb.target_group_arns["notify-svc"]
  container_port        = local.services["notify-svc"].port
  ecr_repository_url    = local.ecr_repository_urls["notify-svc"]
  ecr_repository_arn    = local.ecr_repository_arns["notify-svc"]
  image_tag             = var.initial_image_tag
  cpu                   = var.task_cpu
  memory                = var.task_memory
  desired_count         = var.desired_count
  min_capacity          = var.min_capacity
  max_capacity          = var.max_capacity
  log_retention_days    = var.log_retention_days

  environment = {
    PORT = tostring(local.services["notify-svc"].port)
  }

  rollback_alarm_names = [module.monitoring.error_rate_alarm_names["notify-svc"]]

  depends_on = [module.alb]
}
