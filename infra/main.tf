locals {
  name = "${var.project}-${var.environment}"
}

module "network" {
  source = "./modules/network"

  name              = local.name
  region            = var.region
  vpc_cidr          = var.vpc_cidr
  azs               = var.azs
  nat_gateway_count = var.nat_gateway_count
}

module "rds" {
  source = "./modules/rds"

  name                  = local.name
  vpc_id                = module.network.vpc_id
  subnet_ids            = module.network.database_subnet_ids
  instance_class        = var.db_instance_class
  allocated_storage     = var.db_allocated_storage
  max_allocated_storage = var.db_max_allocated_storage
  multi_az              = var.db_multi_az
  backup_retention_days = var.db_backup_retention_days
  deletion_protection   = var.db_deletion_protection
  skip_final_snapshot   = var.db_skip_final_snapshot
  log_retention_days    = var.log_retention_days
}

locals {
  # Single definition of the services. The ALB uses it for routing now;
  # the ECS module (next part) uses the same map for the containers.
  services = {
    "orders-api" = {
      port              = 8000
      health_check_path = "/health"
      path_patterns     = ["/orders", "/orders/*"]
      priority          = 10
    }
    "notify-svc" = {
      port              = 3000
      health_check_path = "/health"
      path_patterns     = ["/notify", "/notify/*"]
      priority          = 20
    }
  }
}

module "alb" {
  source = "./modules/alb"

  name                  = local.name
  vpc_id                = module.network.vpc_id
  public_subnet_ids     = module.network.public_subnet_ids
  domain_name           = var.domain_name
  route53_zone_id       = var.route53_zone_id
  services              = local.services
  allowed_ingress_cidrs = var.allowed_ingress_cidrs
  deletion_protection   = var.alb_deletion_protection
}
