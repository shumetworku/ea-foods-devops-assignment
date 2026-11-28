variable "name" {
  description = "Name prefix, for example eafoods-staging."
  type        = string
}

variable "vpc_id" {
  type = string
}

variable "public_subnet_ids" {
  description = "Public subnets (one per AZ) for the load balancer."
  type        = list(string)
}

variable "domain_name" {
  description = "Fully qualified domain name served by this ALB."
  type        = string
}

variable "route53_zone_id" {
  description = "Public Route 53 hosted zone that contains domain_name."
  type        = string
}

variable "services" {
  description = "Services routed by path. Priority must be unique per service."
  type = map(object({
    port              = number
    health_check_path = string
    path_patterns     = list(string)
    priority          = number
  }))
}

variable "allowed_ingress_cidrs" {
  description = "IPv4 CIDRs allowed to reach the ALB on ports 80 and 443."
  type        = list(string)
}

variable "deletion_protection" {
  description = "Block deletion of the load balancer."
  type        = bool
}

variable "ssl_policy" {
  description = "TLS policy for the HTTPS listener."
  type        = string
  default     = "ELBSecurityPolicy-TLS13-1-2-2021-06"
}
