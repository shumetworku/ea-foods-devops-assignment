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
