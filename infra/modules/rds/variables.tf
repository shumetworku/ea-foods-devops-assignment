variable "name" {
  description = "Name prefix, for example eafoods-staging."
  type        = string
}

variable "vpc_id" {
  description = "VPC that holds the database."
  type        = string
}

variable "subnet_ids" {
  description = "Database subnet IDs (one per AZ)."
  type        = list(string)
}

variable "instance_class" {
  description = "RDS instance class, for example db.t4g.micro."
  type        = string
}

variable "engine_version" {
  description = "MySQL major version. RDS picks the current minor version."
  type        = string
  default     = "8.4"
}

variable "allocated_storage" {
  description = "Initial storage in GiB."
  type        = number
}

variable "max_allocated_storage" {
  description = "Storage autoscaling ceiling in GiB."
  type        = number
}

variable "db_name" {
  description = "Initial database name."
  type        = string
  default     = "orders"
}

variable "username" {
  description = "Master username. The password is generated and stored by RDS in Secrets Manager."
  type        = string
  default     = "orders_app"
}

variable "multi_az" {
  description = "Run a standby in a second AZ."
  type        = bool
}

variable "backup_retention_days" {
  description = "Automated backup retention (1-35). Must be >= 1 for point-in-time restore."
  type        = number

  validation {
    condition     = var.backup_retention_days >= 1 && var.backup_retention_days <= 35
    error_message = "backup_retention_days must be between 1 and 35."
  }
}

variable "backup_window" {
  description = "Daily backup window in UTC (04:00-05:00 East Africa Time)."
  type        = string
  default     = "01:00-02:00"
}

variable "maintenance_window" {
  description = "Weekly maintenance window in UTC. Must not overlap the backup window."
  type        = string
  default     = "sun:02:00-sun:03:00"
}

variable "deletion_protection" {
  description = "Block deletion of the instance."
  type        = bool
}

variable "skip_final_snapshot" {
  description = "Skip the final snapshot on deletion. Keep false in production."
  type        = bool
}

variable "log_retention_days" {
  description = "CloudWatch retention for the exported database logs."
  type        = number
}
