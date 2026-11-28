project           = "eafoods"
environment       = "production"
region            = "eu-west-1"
azs               = ["eu-west-1a", "eu-west-1b"]
vpc_cidr          = "10.20.0.0/16"
nat_gateway_count = 2

db_instance_class        = "db.t4g.small"
db_allocated_storage     = 20
db_max_allocated_storage = 100
db_multi_az              = true
db_backup_retention_days = 14
db_deletion_protection   = true
db_skip_final_snapshot   = false
log_retention_days       = 90

# Placeholders: replace with a real domain and Route 53 zone before a real apply.
domain_name             = "app.eafoods.example.com"
route53_zone_id         = "Z0000000000EXAMPLE"
allowed_ingress_cidrs   = ["0.0.0.0/0"]
alb_deletion_protection = true

task_cpu           = 256
task_memory        = 512
desired_count      = 2
min_capacity       = 2
max_capacity       = 6
container_insights = true
# Replace with a tag the pipeline has pushed to ECR before the first real apply.
initial_image_tag = "sha-000000000000"
