output "certificate_validation_record" {
  description = "Add this DNS record before the full apply, and keep it: renewals need it."
  value = [for o in aws_acm_certificate.site.domain_validation_options : {
    type  = o.resource_record_type
    name  = o.resource_record_name
    value = o.resource_record_value
  }]
}

output "site_record" {
  description = "Add this DNS record to send visitors to the site."
  value = {
    type  = "CNAME"
    name  = var.domain
    value = aws_cloudfront_distribution.site.domain_name
  }
}

output "github_actions_variables" {
  description = "Variables to set in the site repository's GitHub environment."
  value = {
    S3_BUCKET                  = aws_s3_bucket.site.bucket
    CLOUDFRONT_DISTRIBUTION_ID = aws_cloudfront_distribution.site.id
    AWS_DEPLOY_ROLE_ARN        = aws_iam_role.deploy.arn
  }
}
