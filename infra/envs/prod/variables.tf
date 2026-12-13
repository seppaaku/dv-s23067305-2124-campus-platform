variable "prefix" {
  description = "Variant prefix: k8s namespace, AWS name prefix, secret path."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9-]+$", var.prefix))
    error_message = "prefix must be lowercase letters, digits and dashes."
  }
}

variable "owner" {
  description = "Project owner shown in tags."
  type        = string
}

variable "region" {
  description = "AWS region."
  type        = string
  default     = "us-east-1"
}

variable "availability_zone" {
  description = "AZ used by both subnets."
  type        = string
  default     = "us-east-1a"
}

variable "vpc_cidr" {
  type    = string
  default = "10.205.0.0/16"
}

variable "public_subnet_cidr" {
  type    = string
  default = "10.205.1.0/24"
}

variable "private_subnet_cidr" {
  type    = string
  default = "10.205.11.0/24"
}

variable "instance_type" {
  type    = string
  default = "t3.medium"
}

variable "root_volume_size" {
  description = "Root gp3 volume in GiB."
  type        = number
  default     = 30
}

variable "instance_profile" {
  description = "Learner Lab only allows the pre-created LabInstanceProfile."
  type        = string
  default     = "LabInstanceProfile"
}

variable "k3s_version" {
  type    = string
  default = "v1.37.3+k3s1"
}

variable "helm_version" {
  type    = string
  default = "v3.22.2"
}

variable "password_min_length" {
  description = "Variant password policy."
  type        = number
  default     = 14
}

variable "backup_retention_days" {
  description = "Variant backup retention (S3 lifecycle)."
  type        = number
  default     = 14
}

variable "ecr_keep_images" {
  type    = number
  default = 20
}
