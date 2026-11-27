provider "aws" {
  region = var.aws_region

  default_tags {
    tags = {
      Project     = "cloudops"
      Environment = var.environment
      ManagedBy   = "terraform"
      Owner       = var.owner_tag
    }
  }
}
