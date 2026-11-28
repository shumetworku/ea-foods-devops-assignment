locals {
  # Identical to the names the ecs-service module generates (<env>-<service>).
  # Computed here so monitoring does not depend on the ECS services, which in
  # turn depend on the alarms for automatic rollback.
  service_names = { for s in keys(local.services) : s => "${local.name}-${s}" }
}

module "monitoring" {
  source = "./modules/monitoring"

  name                      = local.name
  alert_email               = var.alert_email
  alb_arn_suffix            = module.alb.arn_suffix
  target_group_arn_suffixes = module.alb.target_group_arn_suffixes
  cluster_name              = aws_ecs_cluster.this.name
  service_names             = local.service_names
  rds_instance_identifier   = module.rds.instance_identifier
}
