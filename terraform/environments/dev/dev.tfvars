# Replace <your-github-username> before running terraform plan / apply
aws_region          = "ap-south-1"
environment         = "dev"
name_prefix         = "cloudops-dev"
owner_tag           = "cloudops-learner"
ecr_repository_name = "cloudops-api"
github_owner        = "<your-github-username>"
github_repo         = "cloudops-app"
allowed_branch      = "main"

# Keep false in Phase 4/5 ($0/hr compute & NAT cost). Set true only during Phase 8 demo.
enable_nat_gateway = false
enable_eks         = false
kubernetes_version = "1.36"
node_instance_type = "t3.medium"
desired_nodes      = 2
