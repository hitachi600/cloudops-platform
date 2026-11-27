output "vpc_id" {
  description = "ID of the CloudOps VPC"
  value       = module.vpc.vpc_id
}

output "private_subnet_ids" {
  description = "Private subnet IDs"
  value       = module.vpc.private_subnet_ids
}

output "ecr_repository_url" {
  description = "Amazon ECR repository URL for Docker image pushes"
  value       = module.ecr.repository_url
}

output "github_actions_role_arn" {
  description = "IAM Role ARN used by GitHub Actions OIDC authentication"
  value       = module.github_oidc.github_actions_role_arn
}

output "eks_cluster_name" {
  description = "EKS cluster name (null when enable_eks is false)"
  value       = var.enable_eks ? module.eks[0].cluster_name : null
}

output "eks_cluster_endpoint" {
  description = "EKS API server endpoint (null when enable_eks is false)"
  value       = var.enable_eks ? module.eks[0].cluster_endpoint : null
}
