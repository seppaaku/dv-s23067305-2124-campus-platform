variable "prefix" {
  description = "Name prefix (also the Kubernetes namespace)."
  type        = string
}

variable "region" {
  description = "AWS region."
  type        = string
}

variable "subnet_id" {
  description = "Public subnet for the k3s node."
  type        = string
}

variable "security_group_id" {
  description = "Security group attached to the node."
  type        = string
}

variable "instance_type" {
  description = "EC2 instance type."
  type        = string
  default     = "t3.medium"
}

variable "root_volume_size" {
  description = "Root gp3 volume size in GiB."
  type        = number
  default     = 30
}

variable "instance_profile" {
  description = "Existing instance profile (Learner Lab: LabInstanceProfile)."
  type        = string
  default     = "LabInstanceProfile"
}

variable "ecr_registry" {
  description = "ECR registry host, e.g. 123456789012.dkr.ecr.us-east-1.amazonaws.com."
  type        = string
}

variable "k3s_version" {
  description = "Pinned k3s version installed by user_data."
  type        = string
}

variable "helm_version" {
  description = "Pinned Helm version installed by user_data."
  type        = string
}
