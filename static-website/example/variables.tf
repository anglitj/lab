variable "aws_account_id" {
  description = "The only AWS account this may run in, for example 123456789012."
  type        = string

  validation {
    condition     = can(regex("^[0-9]{12}$", var.aws_account_id))
    error_message = "Must be a 12-digit AWS account ID."
  }
}

variable "region" {
  description = "Region for the bucket."
  type        = string
}

variable "name" {
  description = "Short site name, for example \"my-site\"."
  type        = string
}

variable "domain" {
  description = "Public hostname, for example www.example.com."
  type        = string
}

variable "github_subject_prefix" {
  description = "See the module's variable of the same name for how to look it up."
  type        = string
}

variable "create_github_oidc_provider" {
  description = "Set to false if the account already has GitHub's OIDC provider."
  type        = bool
  default     = true
}
