variable "project" {
  description = "Short project name used as a prefix for every resource."
  type        = string
}

variable "environment" {
  description = "Deployment environment."
  type        = string

  validation {
    condition     = contains(["staging", "production"], var.environment)
    error_message = "environment must be \"staging\" or \"production\"."
  }
}

variable "region" {
  description = "AWS region."
  type        = string
}

variable "azs" {
  description = "Exactly two availability zones."
  type        = list(string)

  validation {
    condition     = length(var.azs) == 2
    error_message = "Provide exactly two availability zones."
  }
}

variable "vpc_cidr" {
  description = "CIDR block of the VPC."
  type        = string
}

variable "nat_gateway_count" {
  description = "1 = one shared NAT (cheap, staging). 2 = one per AZ (resilient, production)."
  type        = number
}

variable "offline_mode" {
  description = "Run plan without AWS credentials."
  type        = bool
  default     = false
}

variable "db_instance_class" {
  description = "RDS instance class."
  type        = string
}

variable "db_allocated_storage" {
  description = "Initial database storage in GiB."
  type        = number
}

variable "db_max_allocated_storage" {
  description = "Database storage autoscaling ceiling in GiB."
  type        = number
}

variable "db_multi_az" {
  description = "Run the database with a standby in a second AZ."
  type        = bool
}

variable "db_backup_retention_days" {
  description = "Automated backup retention in days (1-35)."
  type        = number
}

variable "db_deletion_protection" {
  description = "Block deletion of the database instance."
  type        = bool
}

variable "db_skip_final_snapshot" {
  description = "Skip the final snapshot on deletion."
  type        = bool
}

variable "log_retention_days" {
  description = "CloudWatch log retention in days."
  type        = number
}

variable "domain_name" {
  description = "Fully qualified domain name for this environment."
  type        = string
}

variable "route53_zone_id" {
  description = "Public Route 53 hosted zone that contains domain_name."
  type        = string
}

variable "allowed_ingress_cidrs" {
  description = "IPv4 CIDRs allowed to reach the load balancer."
  type        = list(string)
}

variable "alb_deletion_protection" {
  description = "Block deletion of the load balancer."
  type        = bool
}
