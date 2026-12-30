output "load_balancer_address" {
  description = "Point your hostname at this with a CNAME record. It changes each time you recreate the app."
  value       = aws_lb.main.dns_name
}

output "task_definitions" {
  description = "The release that Terraform asked for. scripts/smoke-test.sh checks that it is what runs."
  value       = { for name, task in aws_ecs_task_definition.service : name => task.arn }
}
