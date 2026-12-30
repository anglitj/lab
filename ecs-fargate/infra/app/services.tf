# The three parts of the app. Each becomes one ECS service.

locals {
  registry = "${var.aws_account_id}.dkr.ecr.${var.region}.amazonaws.com/${var.project}"

  services = {
    frontend = {
      image         = "frontend"
      command       = ["node", "server.js"]
      port          = 3000
      health_path   = "/healthz" # doesn't call the backend, so a backend outage can't take the page down
      uses_database = false
      min_tasks     = 2
      max_tasks     = 4
    }
    backend = {
      image         = "backend"
      command       = ["node", "dist/server.js"]
      port          = 4000
      health_path   = "/readyz" # also checks the database
      uses_database = true
      min_tasks     = 2
      max_tasks     = 4
    }
    worker = {
      image         = "backend"
      command       = ["node", "dist/worker.js"]
      port          = null # nothing connects to it
      health_path   = null
      uses_database = true
      min_tasks     = 1
      max_tasks     = 4
    }
  }

  web_services      = { for name, service in local.services : name => service if service.port != null }
  database_services = { for name, service in local.services : name => service if service.uses_database }

  # What every container has in common.
  container = {
    essential              = true
    readonlyRootFilesystem = true
    linuxParameters        = { capabilities = { drop = ["ALL"] } }
    logConfiguration = {
      logDriver = "awslogs"
      options = {
        awslogs-group         = aws_cloudwatch_log_group.app.name
        awslogs-region        = var.region
        awslogs-stream-prefix = "ecs"
      }
    }
  }

  # With a CA file, the app also checks that it reached the real database.
  database_settings = {
    environment = [{ name = "DATABASE_CA_FILE", value = "/app/certs/rds-global-bundle.pem" }]
    secrets     = [{ name = "DATABASE_URL", valueFrom = aws_secretsmanager_secret.database_url.arn }]
  }

  # Runs to the end before the app's own container starts. When several tasks start together, a
  # database lock makes them take turns, and all but the first find nothing to do.
  migrate_container = merge(local.container, local.database_settings, {
    name      = "migrate"
    image     = "${local.registry}/backend:${var.image_tag}"
    command   = ["node", "dist/migrate.js"]
    essential = false # it is meant to stop
  })
}

resource "aws_cloudwatch_log_group" "app" {
  name              = "/ecs/${var.project}"
  retention_in_days = 7
}

resource "aws_ecs_cluster" "main" {
  name = var.project
}

resource "aws_ecs_task_definition" "service" {
  for_each = local.services

  family                   = "${var.project}-${each.key}"
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"
  cpu                      = 256 # a quarter of a CPU
  memory                   = 512 # MB, the least that Fargate offers
  execution_role_arn       = aws_iam_role.execution.arn

  container_definitions = jsonencode(concat(
    each.value.uses_database ? [local.migrate_container] : [],
    [merge(
      local.container,
      each.value.uses_database ? local.database_settings : { environment = [], secrets = [] },
      {
        name         = each.key
        image        = "${local.registry}/${each.value.image}:${var.image_tag}"
        command      = each.value.command
        portMappings = each.value.port == null ? [] : [{ containerPort = each.value.port, protocol = "tcp" }]
        dependsOn    = each.value.uses_database ? [{ containerName = "migrate", condition = "SUCCESS" }] : []
      },
    )],
  ))
}

resource "aws_ecs_service" "service" {
  for_each = local.services

  name            = each.key
  cluster         = aws_ecs_cluster.main.id
  task_definition = aws_ecs_task_definition.service[each.key].arn
  launch_type     = "FARGATE"
  desired_count   = each.value.min_tasks

  network_configuration {
    subnets          = [for subnet in aws_subnet.private : subnet.id]
    security_groups  = [aws_security_group.service[each.key].id]
    assign_public_ip = false
  }

  dynamic "load_balancer" {
    for_each = each.value.port == null ? [] : [each.value.port]

    content {
      target_group_arn = aws_lb_target_group.service[each.key].arn
      container_name   = each.key
      container_port   = load_balancer.value
    }
  }

  health_check_grace_period_seconds = each.value.port == null ? null : 60

  # If new tasks keep failing, ECS stops the release and puts the previous version back.
  deployment_circuit_breaker {
    enable   = true
    rollback = true
  }

  wait_for_steady_state = true # "make up" returns when the release has settled

  # Autoscaling changes the number of tasks, so Terraform must not set it back.
  lifecycle {
    ignore_changes = [desired_count]
  }

  # The tasks need all of these to start, and Terraform can't see that from the lines above.
  depends_on = [
    aws_lb_listener.https,
    aws_lb_listener_rule.api,
    aws_secretsmanager_secret_version.database_url,
    aws_iam_role_policy.read_database_url,
    aws_iam_role_policy_attachment.execution,
    aws_nat_gateway.main,
    aws_route_table_association.private,
    aws_vpc_security_group_egress_rule.service_https,
    aws_vpc_security_group_egress_rule.service_database,
    aws_vpc_security_group_ingress_rule.database,
  ]
}
