variable "name" {
  description = "Environment prefix, for example eafoods-staging."
  type        = string
}

variable "service_name" {
  description = "Service name, for example orders-api. Also used as the container name."
  type        = string
}

variable "region" {
  type = string
}

variable "cluster_arn" {
  type = string
}

variable "cluster_name" {
  type = string
}

variable "vpc_id" {
  type = string
}

variable "private_subnet_ids" {
  description = "Private subnets where tasks run."
  type        = list(string)
}

variable "alb_security_group_id" {
  description = "ALB security group. This module adds the ALB egress rule and the service ingress rule."
  type        = string
}

variable "target_group_arn" {
  type = string
}

variable "container_port" {
  type = number
}

variable "ecr_repository_url" {
  type = string
}

variable "ecr_repository_arn" {
  type = string
}

variable "image_tag" {
  description = "Image tag for the FIRST task definition only. Later releases are deployed by the pipeline."
  type        = string
}

variable "cpu" {
  description = "Task CPU units (256 = 0.25 vCPU)."
  type        = number
}

variable "memory" {
  description = "Task memory in MiB."
  type        = number
}

variable "desired_count" {
  description = "Initial number of tasks. Autoscaling changes it afterwards."
  type        = number
}

variable "min_capacity" {
  type = number
}

variable "max_capacity" {
  type = number
}

variable "cpu_target_percent" {
  description = "Average CPU utilisation that autoscaling tries to hold."
  type        = number
  default     = 60
}

variable "health_check_grace_period_seconds" {
  description = "Time after start during which failing ALB health checks are ignored."
  type        = number
  default     = 60
}

variable "log_retention_days" {
  type = number
}

variable "environment" {
  description = "Plain environment variables (not secret)."
  type        = map(string)
  default     = {}
}

variable "secrets" {
  description = "Environment variable name => Secrets Manager secret. json_key selects a field of a JSON secret."
  type = map(object({
    secret_arn = string
    json_key   = optional(string)
  }))
  default = {}
}

variable "migrate_command" {
  description = "If set, also create a one-off task definition that runs this command (database migrations)."
  type        = list(string)
  default     = null
}

variable "rollback_alarm_names" {
  description = "CloudWatch alarms that trigger an automatic deployment rollback when they fire."
  type        = list(string)
  default     = []
}
