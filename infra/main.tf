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
