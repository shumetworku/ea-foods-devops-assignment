variable "name" {
  description = "Name prefix, for example eafoods-staging."
  type        = string
}

variable "region" {
  type = string
}

variable "vpc_cidr" {
  type = string
}

variable "azs" {
  type = list(string)
}

variable "nat_gateway_count" {
  type = number

  validation {
    condition     = var.nat_gateway_count >= 1 && var.nat_gateway_count <= length(var.azs)
    error_message = "nat_gateway_count must be between 1 and the number of AZs."
  }
}
