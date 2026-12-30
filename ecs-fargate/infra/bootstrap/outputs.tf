output "certificate_validation_record" {
  description = "Add this CNAME at your DNS provider once. Leave it there: renewals need it."
  value = [for option in aws_acm_certificate.app.domain_validation_options : {
    name  = option.resource_record_name
    value = option.resource_record_value
  }]
}
