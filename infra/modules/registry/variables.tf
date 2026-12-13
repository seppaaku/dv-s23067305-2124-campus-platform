variable "repository_name" {
  description = "ECR repository name, e.g. dv-s23067305-2124/app."
  type        = string
}

variable "keep_images" {
  description = "How many images the lifecycle policy keeps."
  type        = number
  default     = 20
}
