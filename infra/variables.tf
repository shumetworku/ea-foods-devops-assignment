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
