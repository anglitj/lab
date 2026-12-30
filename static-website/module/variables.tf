variable "name" {
  description = "Short site name, for example \"my-site\". Prefixes the CloudFront and IAM names."
  type        = string
}

variable "bucket_name" {
  description = "S3 bucket for the site's files. Must be unique across all of AWS."
  type        = string
}

variable "domain" {
  description = "Public hostname, for example www.example.com."
  type        = string
}

variable "github_oidc_provider_arn" {
  description = "ARN of the account's GitHub OIDC provider. An account can have only one."
  type        = string
}

variable "github_subject_prefix" {
  description = <<-EOT
    Start of the "sub" claim in the site repository's GitHub OIDC tokens. Newer repositories
    include numeric IDs, so look it up instead of guessing:
    gh api repos/OWNER/REPO/actions/oidc/customization/sub --jq .sub_claim_prefix
  EOT
  type        = string

  validation {
    condition     = can(regex("^repo:[^/*]+/[^:*]+$", var.github_subject_prefix))
    error_message = "Must look like repo:OWNER/REPO or repo:OWNER@ID/REPO@ID, with no wildcards."
  }
}

variable "github_environment" {
  description = "GitHub environment of the deploy job. Only jobs in it can assume the deploy role."
  type        = string
  default     = "production"
}

variable "price_class" {
  description = "Which CloudFront locations serve the site. PriceClass_100 is cheapest, but leaves out Asia."
  type        = string
  default     = "PriceClass_All"
}

variable "content_security_policy" {
  description = "Content-Security-Policy header. It depends on what the site loads, so null leaves it out."
  type        = string
  default     = null
}

variable "noncurrent_version_days" {
  description = "How long replaced files stay recoverable."
  type        = number
  default     = 30
}
