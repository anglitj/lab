# Local state on purpose: this configuration creates the bucket that every other
# configuration stores its state in, so that bucket cannot exist yet.
terraform {
  required_version = ">= 1.10, < 2.0.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.75" # any 6.x from 6.75; .terraform.lock.hcl pins the exact one
    }
  }
}

provider "aws" {
  region              = var.region
  allowed_account_ids = [var.aws_account_id] # refuse to run against any other account

  # Applied to every resource, so they are easy to find in a shared account.
  default_tags {
    tags = {
      Project   = var.project
      ManagedBy = "terraform"
      Stack     = "bootstrap"
    }
  }
}
