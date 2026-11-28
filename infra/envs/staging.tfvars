project           = "eafoods"
environment       = "staging"
region            = "eu-west-1"
azs               = ["eu-west-1a", "eu-west-1b"]
vpc_cidr          = "10.10.0.0/16"
nat_gateway_count = 1

db_instance_class        = "db.t4g.micro"
db_allocated_storage     = 20
db_max_allocated_storage = 50
db_multi_az              = false
db_backup_retention_days = 3
db_deletion_protection   = false
db_skip_final_snapshot   = true
log_retention_days       = 14
