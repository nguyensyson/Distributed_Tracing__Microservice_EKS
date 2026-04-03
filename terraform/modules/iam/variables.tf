variable "project_name" {
  description = "Project name used for resource naming and tagging"
  type        = string
}

variable "tags" {
  description = "Additional tags to apply to all resources"
  type        = map(string)
  default     = {}
}
