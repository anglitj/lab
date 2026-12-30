# One site. Copy this folder for each new site, and change backend.hcl and terraform.tfvars.

terraform {
  required_version = ">= 1.10"

  # Bucket, key and region come from backend.hcl, which Git ignores.
  backend "s3" {
    encrypt      = true
    use_lockfile = true # stops two runs writing at once
  }

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}

locals {
  tags = {
    Project   = var.name
    ManagedBy = "terraform"
  }
}

provider "aws" {
  region              = var.region
  allowed_account_ids = [var.aws_account_id] # refuse to run against any other account

  default_tags {
    tags = local.tags
  }
}

# CloudFront only accepts certificates from us-east-1.
provider "aws" {
  alias               = "us_east_1"
  region              = "us-east-1"
  allowed_account_ids = [var.aws_account_id]

  default_tags {
    tags = local.tags
  }
}

# An AWS account can hold only one of these, so other projects may already have made it.
resource "aws_iam_openid_connect_provider" "github" {
  count = var.create_github_oidc_provider ? 1 : 0

  url            = "https://token.actions.githubusercontent.com"
  client_id_list = ["sts.amazonaws.com"]
}

data "aws_iam_openid_connect_provider" "github" {
  count = var.create_github_oidc_provider ? 0 : 1

  url = "https://token.actions.githubusercontent.com"
}

module "site" {
  source = "../module"

  providers = {
    aws           = aws
    aws.us_east_1 = aws.us_east_1
  }

  name        = var.name
  bucket_name = "${var.name}-site-${var.aws_account_id}"
  domain      = var.domain

  github_oidc_provider_arn = one(concat(
    aws_iam_openid_connect_provider.github[*].arn,
    data.aws_iam_openid_connect_provider.github[*].arn,
  ))
  github_subject_prefix = var.github_subject_prefix
}
