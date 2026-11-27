terraform {
  required_version = "~> 1.17.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
    tls = {
      source  = "hashicorp/tls"
      version = "~> 4.0"
    }
  }

  # After running terraform/bootstrap once, uncomment or copy backend.tf.example
  # to backend.tf and run: terraform init -migrate-state -backend-config=environments/dev/backend.hcl
}
