# The ONLY path to the database: MySQL from the orders-api tasks.
# Both directions are explicit, and both reference security groups, not CIDRs.
resource "aws_vpc_security_group_ingress_rule" "rds_from_orders_api" {
  security_group_id            = module.rds.security_group_id
  referenced_security_group_id = module.orders_api.security_group_id
  description                  = "MySQL from orders-api tasks"
  from_port                    = 3306
  to_port                      = 3306
  ip_protocol                  = "tcp"
}

resource "aws_vpc_security_group_egress_rule" "orders_api_to_rds" {
  security_group_id            = module.orders_api.security_group_id
  referenced_security_group_id = module.rds.security_group_id
  description                  = "MySQL to the database"
  from_port                    = 3306
  to_port                      = 3306
  ip_protocol                  = "tcp"
}
