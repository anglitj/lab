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
      tasks         = 2
    }
    backend = {
      image         = "backend"
      command       = ["node", "dist/server.js"]
      port          = 4000
      health_path   = "/readyz" # also checks the database
      uses_database = true
      tasks         = 2
    }
    worker = {
      image         = "backend"
      command       = ["node", "dist/worker.js"]
      port          = null # nothing connects to it
      health_path   = null
      uses_database = true
      tasks         = 2
    }
  }

  web_services = { for name, service in local.services : name => service if service.port != null }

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

resource "aws_ecs_task_definition" "service" {
  for_each = local.services

  family                   = "${var.project}-${each.key}"
  requires_compatibilities = ["EC2"]
  network_mode             = "bridge" # share the instance's network
  cpu                      = 256      # a quarter of a CPU
  memory                   = 256      # MB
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
        portMappings = each.value.port == null ? [] : [{ containerPort = each.value.port, hostPort = 0, protocol = "tcp" }] # 0 = any free port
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
  desired_count   = each.value.tasks

  capacity_provider_strategy {
    capacity_provider = aws_ecs_capacity_provider.main.name
    weight            = 1
  }

  # Put the copies in different zones, then on different instances.
  ordered_placement_strategy {
    type  = "spread"
    field = "attribute:ecs.availability-zone"
  }

  ordered_placement_strategy {
    type  = "spread"
    field = "instanceId"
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

  # The tasks need all of these to start, and Terraform can't see that from the lines above.
  depends_on = [
    aws_ecs_cluster_capacity_providers.main,
    aws_lb_listener.https,
    aws_lb_listener_rule.api,
    aws_secretsmanager_secret_version.database_url,
    aws_iam_role_policy.read_database_url,
    aws_iam_role_policy_attachment.execution,
    aws_vpc_security_group_egress_rule.instance_database,
    aws_vpc_security_group_ingress_rule.database,
  ]
}
