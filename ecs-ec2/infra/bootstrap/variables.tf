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
  description = "AWS region for every resource."
  type        = string
}

variable "project" {
  description = "Prefix for resource names."
  type        = string

  # Load balancer target groups allow 32 characters, and "-frontend" takes 9.
  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{1,21}[a-z0-9]$", var.project))
    error_message = "Use 3 to 23 lowercase letters, digits and hyphens, starting with a letter."
  }
}

variable "hostname" {
  description = "The app's address, on a domain you own."
  type        = string
}
