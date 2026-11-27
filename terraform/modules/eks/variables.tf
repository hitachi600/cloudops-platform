variable "cluster_name" {
  description = "Name of the EKS cluster"
  type        = string
}

variable "kubernetes_version" {
  description = "EKS Kubernetes version (use active standard support to avoid extended-support surcharge)"
  type        = string
  default     = "1.36"
}

variable "private_subnet_ids" {
  description = "Private subnet IDs for EKS control plane ENIs and worker nodes"
  type        = list(string)
}

variable "node_instance_type" {
  description = "EC2 instance type for worker nodes (t3.medium recommended for ArgoCD + monitoring)"
  type        = string
  default     = "t3.medium"
}

variable "node_capacity_type" {
  description = "ON_DEMAND or SPOT"
  type        = string
  default     = "ON_DEMAND"
}

variable "desired_nodes" {
  description = "Desired number of worker nodes"
  type        = number
  default     = 2
}

variable "max_nodes" {
  description = "Maximum number of worker nodes"
  type        = number
  default     = 3
}

variable "enable_public_api_access" {
  description = "Enable public Kubernetes API endpoint (restrict allowed_api_cidrs to your IP/32 when possible)"
  type        = bool
  default     = true
}

variable "allowed_api_cidrs" {
  description = "CIDR blocks permitted to access the EKS public API endpoint (restrict to your <IP>/32)"
  type        = list(string)
  default     = ["127.0.0.1/32"]
}

variable "log_retention_days" {
  description = "CloudWatch log retention in days to control logging storage costs"
  type        = number
  default     = 7
}
