variable "aws_region" {
  description = "AWS region for CloudOps infrastructure"
  type        = string
  default     = "ap-south-1"
}

variable "environment" {
  description = "Deployment environment name (e.g., dev)"
  type        = string
  default     = "dev"
}

variable "owner_tag" {
  description = "Owner tag applied to all AWS resources for cost attribution"
  type        = string
  default     = "cloudops-learner"
}

variable "name_prefix" {
  description = "Naming prefix for AWS resources"
  type        = string
  default     = "cloudops-dev"
}

variable "vpc_cidr" {
  description = "VPC CIDR block"
  type        = string
  default     = "10.0.0.0/16"
}

variable "enable_nat_gateway" {
  description = "Enable NAT Gateway (keep false until EKS demo to avoid $0.056/hr idle cost)"
  type        = bool
  default     = false
}

variable "ecr_repository_name" {
  description = "Name of the Amazon ECR repository"
  type        = string
  default     = "cloudops-api"
}

variable "github_owner" {
  description = "GitHub username or organization that owns cloudops-app"
  type        = string
}

variable "github_repo" {
  description = "GitHub application repository name"
  type        = string
  default     = "cloudops-app"
}

variable "allowed_branch" {
  description = "GitHub branch allowed to assume the AWS OIDC role"
  type        = string
  default     = "main"
}

variable "enable_eks" {
  description = "Provision EKS cluster and nodes (keep false until Phase 8 live demo)"
  type        = bool
  default     = false
}

variable "kubernetes_version" {
  description = "EKS Kubernetes minor version"
  type        = string
  default     = "1.36"
}

variable "node_instance_type" {
  description = "EC2 instance type for EKS worker nodes"
  type        = string
  default     = "t3.medium"
}

variable "desired_nodes" {
  description = "Desired EKS worker node count"
  type        = number
  default     = 2
}

variable "allowed_api_cidrs" {
  description = "CIDRs allowed to reach the EKS public API endpoint (override with your <IP>/32 during Phase 8 demo)"
  type        = list(string)
  default     = ["127.0.0.1/32"]
}
