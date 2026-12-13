variable "secret_name" {
  description = "Secrets Manager secret name (variant: <prefix>/app)."
  type        = string
}

variable "password_min_length" {
  description = "Variant password policy minimum length."
  type        = number
  default     = 14
}
