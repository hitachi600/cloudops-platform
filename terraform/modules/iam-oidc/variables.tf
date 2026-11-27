variable "name_prefix" {
  description = "Prefix for IAM role and policy names"
  type        = string
}

variable "github_owner" {
  description = "GitHub username or organization that owns cloudops-app"
  type        = string
}

variable "github_repo" {
  description = "GitHub repository name allowed to assume the OIDC role"
  type        = string
  default     = "cloudops-app"
}

variable "allowed_branch" {
  description = "Branch allowed to push images to ECR via OIDC"
  type        = string
  default     = "main"
}

variable "ecr_repository_arn" {
  description = "ARN of the target ECR repository for least-privilege scoping"
  type        = string
}

variable "create_oidc_provider" {
  description = "Set false if the AWS account already has a GitHub OIDC provider configured"
  type        = bool
  default     = true
}

variable "existing_oidc_provider_arn" {
  description = "ARN of existing GitHub OIDC provider when create_oidc_provider is false"
  type        = string
  default     = ""
}
