variable "prefix" {
  description = "Name prefix for every resource (variant prefix)."
  type        = string
}

variable "vpc_cidr" {
  description = "VPC CIDR block."
  type        = string
}

variable "public_subnet_cidr" {
  description = "CIDR of the single public subnet (k3s node)."
  type        = string
}

variable "private_subnet_cidr" {
  description = "CIDR of the isolated private subnet (no internet route)."
  type        = string
}

variable "availability_zone" {
  description = "AZ for both subnets."
  type        = string
}
