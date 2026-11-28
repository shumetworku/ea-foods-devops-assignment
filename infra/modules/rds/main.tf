locals {
  identifier = "${var.name}-mysql"
  log_types  = ["error", "slowquery"]
}

resource "aws_db_subnet_group" "this" {
  name       = "${var.name}-db"
  subnet_ids = var.subnet_ids

  tags = { Name = "${var.name}-db" }
}

# No rules here on purpose. The root module adds a single ingress rule
# (3306 from the orders-api service security group) once that service exists.
# With no egress rules, the database cannot initiate any outbound connection.
resource "aws_security_group" "rds" {
  name        = "${var.name}-rds"
  description = "RDS MySQL. Ingress only from the orders-api service security group."
  vpc_id      = var.vpc_id

  tags = { Name = "${var.name}-rds" }
}

resource "aws_db_parameter_group" "this" {
  name   = "${var.name}-mysql84"
  family = "mysql8.4"

  # Reject any connection that is not encrypted with TLS.
  parameter {
    name  = "require_secure_transport"
    value = "1"
  }

  parameter {
    name  = "slow_query_log"
    value = "1"
  }

  parameter {
    name  = "long_query_time"
    value = "2"
  }
}

# Created here so retention is set. Otherwise RDS creates them with no expiry.
resource "aws_cloudwatch_log_group" "rds" {
  for_each = toset(local.log_types)

  name              = "/aws/rds/instance/${local.identifier}/${each.key}"
  retention_in_days = var.log_retention_days
}

resource "aws_db_instance" "this" {
  identifier     = local.identifier
  engine         = "mysql"
  engine_version = var.engine_version
  instance_class = var.instance_class

  db_name  = var.db_name
  username = var.username

  # RDS generates the password and stores it in Secrets Manager (JSON with
  # "username" and "password"). It never appears in code, tfvars or state.
  manage_master_user_password = true

  allocated_storage     = var.allocated_storage
  max_allocated_storage = var.max_allocated_storage
  storage_type          = "gp3"
  storage_encrypted     = true

  db_subnet_group_name   = aws_db_subnet_group.this.name
  vpc_security_group_ids = [aws_security_group.rds.id]
  publicly_accessible    = false
  multi_az               = var.multi_az
  parameter_group_name   = aws_db_parameter_group.this.name

  backup_retention_period = var.backup_retention_days
  backup_window           = var.backup_window
  maintenance_window      = var.maintenance_window
  copy_tags_to_snapshot   = true

  auto_minor_version_upgrade      = true
  deletion_protection             = var.deletion_protection
  skip_final_snapshot             = var.skip_final_snapshot
  final_snapshot_identifier       = var.skip_final_snapshot ? null : "${local.identifier}-final"
  enabled_cloudwatch_logs_exports = local.log_types
  apply_immediately               = false

  tags = { Name = local.identifier }

  # Storage autoscaling changes this value outside Terraform. Without this,
  # the next plan would try to shrink the disk (which RDS refuses).
  lifecycle {
    ignore_changes = [allocated_storage]
  }

  depends_on = [aws_cloudwatch_log_group.rds]
}
