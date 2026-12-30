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

variable "allowed_cidr" {
  description = "The only addresses that can open the app, for example 203.0.113.7/32."
  type        = string

  validation {
    condition     = can(cidrhost(var.allowed_cidr, 0)) && var.allowed_cidr != "0.0.0.0/0"
    error_message = "Must be an address range such as 203.0.113.7/32. The app has no login, so not 0.0.0.0/0."
  }
}

variable "image_tag" {
  description = "Tag of the images to run: the Git commit that last changed the app."
  type        = string
}

variable "vpc_cidr" {
  description = "Address range of the network."
  type        = string
  default     = "10.30.0.0/16"
}
