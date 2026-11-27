# ==============================================================================
# CloudOps Root Infrastructure Stack
# Composes VPC, Amazon ECR, GitHub OIDC IAM Role, and optional EKS cluster.
# ==============================================================================

locals {
  cluster_name = "${var.name_prefix}-eks"
}

module "vpc" {
  source = "./modules/vpc"

  name_prefix        = var.name_prefix
  aws_region         = var.aws_region
  vpc_cidr           = var.vpc_cidr
  cluster_name       = local.cluster_name
  enable_nat_gateway = var.enable_nat_gateway
}

module "ecr" {
  source = "./modules/ecr"

  repository_name = var.ecr_repository_name
}

module "github_oidc" {
  source = "./modules/iam-oidc"

  name_prefix        = var.name_prefix
  github_owner       = var.github_owner
  github_repo        = var.github_repo
  allowed_branch     = var.allowed_branch
  ecr_repository_arn = module.ecr.repository_arn
}

# Cost control: EKS is gated behind enable_eks so Phase 4/5 do not incur $0.10/hr control-plane charges.
module "eks" {
  count  = var.enable_eks ? 1 : 0
  source = "./modules/eks"

  cluster_name       = local.cluster_name
  kubernetes_version = var.kubernetes_version
  private_subnet_ids = module.vpc.private_subnet_ids
  node_instance_type = var.node_instance_type
  desired_nodes      = var.desired_nodes
  allowed_api_cidrs  = var.allowed_api_cidrs
}
