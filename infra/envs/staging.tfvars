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

# Placeholders: replace with a real domain and Route 53 zone before a real apply.
domain_name             = "staging.eafoods.example.com"
route53_zone_id         = "Z0000000000EXAMPLE"
allowed_ingress_cidrs   = ["0.0.0.0/0"]
alb_deletion_protection = false

task_cpu           = 256
task_memory        = 512
desired_count      = 1
min_capacity       = 1
max_capacity       = 2
container_insights = false
# Replace with a tag the pipeline has pushed to ECR before the first real apply.
initial_image_tag = "sha-000000000000"
