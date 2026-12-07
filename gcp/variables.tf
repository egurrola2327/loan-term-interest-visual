variable "project" {
  description = "Short project name used in resource names."
  type        = string
  default     = "webapp"

  validation {
    condition     = can(regex("^[a-z0-9]{3,10}$", var.project))
    error_message = "project must be 3-10 lowercase letters or numbers."
  }
}

variable "environment" {
  description = "dev or prod. Must match the current workspace."
  type        = string

  validation {
    condition     = contains(["dev", "prod"], var.environment)
    error_message = "environment must be \"dev\" or \"prod\"."
  }
}

variable "gcp_project_id" {
  description = "Your Google Cloud project ID."
  type        = string
}

variable "region" {
  description = "Google Cloud region."
  type        = string
  default     = "us-central1"
}

variable "image" {
  description = "Container image to run. The default is Google's sample until you push your own."
  type        = string
  default     = "us-docker.pkg.dev/cloudrun/container/hello"
}
