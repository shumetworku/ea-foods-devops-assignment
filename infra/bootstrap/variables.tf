variable "region" {
  description = "AWS region for all resources."
  type        = string
  default     = "eu-west-1"
}

variable "project" {
  description = "Short project name used as a prefix for every resource."
  type        = string
  default     = "eafoods"
}

variable "github_repo" {
  description = "GitHub repository (owner/name) allowed to assume the CI roles."
  type        = string
  default     = "shumetworku/ea-foods-devops-assignment"
}

variable "environments" {
  description = "Deployment environments. Names must match the GitHub Environments."
  type        = set(string)
  default     = ["staging", "production"]
}

variable "services" {
  description = "Services that each get an ECR repository."
  type        = set(string)
  default     = ["orders-api", "notify-svc"]
}

variable "offline_mode" {
  description = "Run plan without AWS credentials (uses a dummy account ID)."
  type        = bool
  default     = false
}
