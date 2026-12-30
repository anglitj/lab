# scripts/terraform.sh fills these in from .env.

variable "aws_account_id" {
  description = "The only AWS account this may run in."
  type        = string

  validation {
    condition     = can(regex("^[0-9]{12}$", var.aws_account_id))
    error_message = "Must be a 12-digit AWS account ID."
  }
}

variable "region" {
  description = "AWS region for all resources."
  type        = string
}

variable "project" {
  description = "Cluster name, prefix for resource names, and the value of the Project tag."
  type        = string
}

variable "hostname" {
  description = "Public name of the app. infra/bootstrap makes the certificate for it."
  type        = string
}

variable "kubernetes_version" {
  description = "EKS version. Keep it in standard support: extended support costs six times more."
  type        = string
  default     = "1.36"
}

variable "admin_principal_arn" {
  description = "IAM user or role that gets full access to the cluster."
  type        = string
}

variable "git_repo_url" {
  description = "Repository that Argo CD deploys from."
  type        = string
}

variable "git_path" {
  description = "Where this project is in that repository, or \".\" for the root."
  type        = string
}

variable "git_revision" {
  description = "Branch that Argo CD follows."
  type        = string
  default     = "main"
}

variable "admin_cidr" {
  description = "The only addresses that can reach the Kubernetes API and the app. scripts/terraform.sh sets your current IP."
  type        = string

  validation {
    condition     = can(cidrhost(var.admin_cidr, 0)) && !endswith(var.admin_cidr, "/0")
    error_message = "Must be a CIDR such as 203.0.113.7/32, and not open to everyone."
  }
}
