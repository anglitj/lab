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
  description = "Prefix for resource names, and the value of the Project tag."
  type        = string
}

variable "hostname" {
  description = "Public name of the app. infra/cluster uses the same one."
  type        = string
}

variable "github_subject_prefix" {
  description = <<-EOT
    Start of the "sub" claim in your repository's GitHub OIDC tokens. Newer repositories
    include numeric owner and repository IDs. Look it up:
    gh api repos/OWNER/REPO/actions/oidc/customization/sub --jq .sub_claim_prefix
  EOT
  type        = string

  validation {
    condition     = can(regex("^repo:[^/*]+/[^:*]+$", var.github_subject_prefix))
    error_message = "Must look like repo:OWNER/REPO or repo:OWNER@ID/REPO@ID, with no wildcards."
  }
}

variable "create_github_oidc_provider" {
  description = "Set to false if the account already has GitHub's OIDC provider."
  type        = bool
}

variable "budget_email" {
  description = "Address for budget alerts."
  type        = string
}

variable "budget_limit_usd" {
  description = "Monthly limit in US dollars for the whole AWS account, not just this project."
  type        = number
  default     = 50
}
