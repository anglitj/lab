# The cluster and the instances it runs on. Fargate has no equivalent of this file.

resource "aws_ecs_cluster" "main" {
  name = var.project
}

# Amazon's image with Docker and the ECS agent installed.
data "aws_ssm_parameter" "ecs_image" {
  name = "/aws/service/ecs/optimized-ami/amazon-linux-2023/recommended/image_id"
}

resource "aws_launch_template" "instance" {
  name                   = var.project
  image_id               = data.aws_ssm_parameter.ecs_image.insecure_value # a public ID, not a secret
  instance_type          = "t3.small"                                      # the README has the capacity sums
  vpc_security_group_ids = [aws_security_group.instance.id]
  update_default_version = true

  iam_instance_profile {
    arn = aws_iam_instance_profile.instance.arn
  }

  # Without this line the instance starts normally but never joins the cluster.
  user_data = base64encode(<<-EOT
    #!/bin/bash
    echo "ECS_CLUSTER=${aws_ecs_cluster.main.name}" >> /etc/ecs/ecs.config
  EOT
  )

  # A hop limit of 1 lets the instance ask for its AWS credentials, but not the containers on it:
  # they are one network hop further away.
  metadata_options {
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
  }

  block_device_mappings {
    device_name = "/dev/xvda"

    ebs {
      volume_size = 30 # GB, the size of Amazon's image
      volume_type = "gp3"
      encrypted   = true
    }
  }

  tag_specifications {
    resource_type = "instance"
    tags          = { Name = var.project }
  }
}

resource "aws_autoscaling_group" "instance" {
  name                = var.project
  min_size            = 2 # one in each zone
  max_size            = 4
  vpc_zone_identifier = [for subnet in aws_subnet.private : subnet.id]

  # A new launch template version applies to new instances. It doesn't replace running ones.
  launch_template {
    id      = aws_launch_template.instance.id
    version = aws_launch_template.instance.latest_version
  }

  # ECS adds this tag itself. Without it here, Terraform would keep removing it.
  tag {
    key                 = "AmazonECSManaged"
    value               = "true"
    propagate_at_launch = true
  }

  # ECS changes the number of instances, so Terraform must not set it back.
  lifecycle {
    ignore_changes = [desired_capacity]
  }

  # An instance needs its permissions and a way out to join the cluster.
  depends_on = [
    aws_iam_role_policy_attachment.instance,
    aws_nat_gateway.main,
    aws_route_table_association.private,
    aws_vpc_security_group_egress_rule.instance_https,
  ]
}

# Lets ECS add an instance when tasks don't fit, and remove it when it is no longer needed.
resource "aws_ecs_capacity_provider" "main" {
  name = var.project

  auto_scaling_group_provider {
    auto_scaling_group_arn = aws_autoscaling_group.instance.arn

    # Moves tasks away before an instance is removed.
    managed_draining = "ENABLED"

    # When enabled, this protects busy instances from removal, which also blocks "make down".
    managed_termination_protection = "DISABLED"

    managed_scaling {
      status          = "ENABLED"
      target_capacity = 100 # percent: no spare instances
    }
  }
}

resource "aws_ecs_cluster_capacity_providers" "main" {
  cluster_name       = aws_ecs_cluster.main.name
  capacity_providers = [aws_ecs_capacity_provider.main.name]
}
