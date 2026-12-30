terraform {
  required_version = ">= 1.10, < 2.0.0"

  # State lives in the bucket that infra/bootstrap created. scripts/terraform.sh passes its name
  # and region.
  backend "s3" {
    key          = "cluster/terraform.tfstate"
    use_lockfile = true # stops two runs writing at once
  }

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.75" # any 6.x from 6.75; .terraform.lock.hcl pins the exact one
    }
    helm = {
      source  = "hashicorp/helm"
      version = "~> 3.3"
    }
  }
}

provider "aws" {
  region              = var.region
  allowed_account_ids = [var.aws_account_id] # refuse to run against any other account

  default_tags {
    tags = {
      Project   = var.project
      ManagedBy = "terraform"
      Stack     = "cluster" # scripts/check-leftovers.sh searches for this
    }
  }
}

# Signs in to the cluster with a short-lived token from the AWS CLI, like kubectl does.
provider "helm" {
  kubernetes = {
    host                   = module.eks.cluster_endpoint
    cluster_ca_certificate = base64decode(module.eks.cluster_certificate_authority_data)
    exec = {
      api_version = "client.authentication.k8s.io/v1"
      command     = "aws"
      args = [
        "eks", "get-token", "--cluster-name", module.eks.cluster_name,
        "--region", var.region,
      ]
    }
  }
}
