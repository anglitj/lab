# The certificate from infra/bootstrap. This fails until AWS has validated it.
data "aws_acm_certificate" "app" {
  domain      = var.hostname
  statuses    = ["ISSUED"]
  most_recent = true
}

# Public on purpose, but its security group only lets one address range in.
#trivy:ignore:AWS-0053
resource "aws_lb" "main" {
  name                       = var.project
  load_balancer_type         = "application"
  security_groups            = [aws_security_group.alb.id]
  subnets                    = [for subnet in aws_subnet.public : subnet.id]
  drop_invalid_header_fields = true

  depends_on = [aws_internet_gateway.main]
}

resource "aws_lb_target_group" "service" {
  for_each = local.web_services

  name        = "${var.project}-${each.key}"
  vpc_id      = aws_vpc.main.id
  target_type = "instance" # tasks share their instance's address, each on its own port
  protocol    = "HTTP"
  port        = each.value.port # required, but ECS registers the real port of each task

  # How long a stopping task may finish its open requests. The default is 5 minutes.
  deregistration_delay = 30

  # The load balancer asks each task directly, so these paths stay private.
  health_check {
    path                = each.value.health_path
    interval            = 10
    timeout             = 5
    healthy_threshold   = 2
    unhealthy_threshold = 3
  }
}

resource "aws_lb_listener" "http" {
  load_balancer_arn = aws_lb.main.arn
  port              = 80
  protocol          = "HTTP"

  default_action {
    type = "redirect"

    redirect {
      port        = "443"
      protocol    = "HTTPS"
      status_code = "HTTP_301"
    }
  }
}

# Everything goes to the frontend, except /api.
resource "aws_lb_listener" "https" {
  load_balancer_arn = aws_lb.main.arn
  port              = 443
  protocol          = "HTTPS"
  ssl_policy        = "ELBSecurityPolicy-TLS13-1-2-2021-06"
  certificate_arn   = data.aws_acm_certificate.app.arn

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.service["frontend"].arn
  }
}

# Only /api is public. The backend's health and metrics routes are outside it.
resource "aws_lb_listener_rule" "api" {
  listener_arn = aws_lb_listener.https.arn
  priority     = 100

  condition {
    path_pattern {
      values = ["/api/*"]
    }
  }

  action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.service["backend"].arn
  }
}
