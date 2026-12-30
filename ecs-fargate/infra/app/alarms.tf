# These show up in the CloudWatch console but notify nobody. To get an email, add an SNS topic and
# set alarm_actions.

resource "aws_cloudwatch_metric_alarm" "healthy_tasks" {
  for_each = local.web_services

  alarm_name          = "${var.project}-${each.key}-too-few-healthy"
  alarm_description   = "Fewer than ${each.value.min_tasks} ${each.key} tasks pass their health check."
  namespace           = "AWS/ApplicationELB"
  metric_name         = "HealthyHostCount"
  statistic           = "Minimum"
  comparison_operator = "LessThanThreshold"
  threshold           = each.value.min_tasks
  period              = 60
  evaluation_periods  = 2
  treat_missing_data  = "breaching" # no data can mean no tasks at all

  dimensions = {
    LoadBalancer = aws_lb.main.arn_suffix
    TargetGroup  = aws_lb_target_group.service[each.key].arn_suffix
  }
}

resource "aws_cloudwatch_metric_alarm" "database_cpu" {
  alarm_name          = "${var.project}-database-cpu-high"
  alarm_description   = "The database has used 80% of its CPU for 3 minutes."
  namespace           = "AWS/RDS"
  metric_name         = "CPUUtilization"
  statistic           = "Average"
  comparison_operator = "GreaterThanOrEqualToThreshold"
  threshold           = 80
  period              = 60
  evaluation_periods  = 3

  dimensions = { DBInstanceIdentifier = aws_db_instance.main.identifier }
}

resource "aws_cloudwatch_metric_alarm" "database_storage" {
  alarm_name          = "${var.project}-database-storage-low"
  alarm_description   = "The database has less than 2 GB of free disk space."
  namespace           = "AWS/RDS"
  metric_name         = "FreeStorageSpace"
  statistic           = "Minimum"
  comparison_operator = "LessThanThreshold"
  threshold           = 2 * 1024 * 1024 * 1024 # bytes
  period              = 60
  evaluation_periods  = 1

  dimensions = { DBInstanceIdentifier = aws_db_instance.main.identifier }
}
