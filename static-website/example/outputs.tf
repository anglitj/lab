output "certificate_validation_record" {
  description = "Add this DNS record before the full apply, and keep it: renewals need it."
  value       = module.site.certificate_validation_record
}

output "site_record" {
  description = "Add this DNS record to send visitors to the site."
  value       = module.site.site_record
}

output "github_actions_variables" {
  description = "Variables to set in the site repository's GitHub environment."
  value       = module.site.github_actions_variables
}
