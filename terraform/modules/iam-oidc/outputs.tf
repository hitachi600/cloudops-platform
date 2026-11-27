output "github_actions_role_arn" {
  description = "IAM Role ARN configured in GitHub Actions OIDC step"
  value       = aws_iam_role.github_ecr_push.arn
}

output "oidc_provider_arn" {
  description = "ARN of the GitHub OIDC identity provider"
  value       = local.oidc_provider_arn
}
