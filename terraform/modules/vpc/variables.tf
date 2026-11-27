variable "name_prefix" {
  description = "Prefix used for naming VPC resources"
  type        = string
}

variable "aws_region" {
  description = "AWS region (used for S3 VPC Gateway Endpoint)"
  type        = string
}

variable "vpc_cidr" {
  description = "CIDR block for the VPC"
  type        = string
  default     = "10.0.0.0/16"
}

variable "cluster_name" {
  description = "EKS cluster name for Kubernetes subnet discovery tags"
  type        = string
}

variable "enable_nat_gateway" {
  description = "Toggle NAT Gateway creation (keep false until EKS cloud demo to save ~$0.056/hr)"
  type        = bool
  default     = false
}
