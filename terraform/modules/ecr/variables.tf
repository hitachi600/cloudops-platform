variable "repository_name" {
  description = "Name of the Amazon ECR repository"
  type        = string
}

variable "force_delete" {
  description = "Allow Terraform destroy to delete the ECR repo even when it contains demo images"
  type        = bool
  default     = true
}
