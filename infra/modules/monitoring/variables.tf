variable "name" {
  description = "Environment prefix, for example eafoods-staging."
  type        = string
}

variable "alert_email" {
  description = "Email address subscribed to alarm notifications. null = no subscription."
  type        = string
  default     = null
}

variable "alb_arn_suffix" {
  description = "ARN suffix of the load balancer (CloudWatch dimension)."
  type        = string
}

variable "target_group_arn_suffixes" {
  description = "Service name => target group ARN suffix (CloudWatch dimension)."
  type        = map(string)
}

variable "cluster_name" {
  type = string
}

variable "service_names" {
  description = "Service key => ECS service name."
  type        = map(string)
}

variable "rds_instance_identifier" {
  type = string
}

variable "cpu_alarm_threshold" {
  description = "Average CPU percent that raises the high-CPU alarms."
  type        = number
  default     = 80
}

variable "error_rate_threshold_percent" {
  description = "Target 5xx percentage that raises the error-rate alarm."
  type        = number
  default     = 5
}

variable "min_requests_for_error_rate" {
  description = "Minimum requests per minute before the error rate is evaluated."
  type        = number
  default     = 10
}

variable "rds_min_free_storage_bytes" {
  description = "Free storage that raises the RDS storage alarm (storage autoscaling normally acts first)."
  type        = number
  default     = 1073741824 # 1 GiB
}
