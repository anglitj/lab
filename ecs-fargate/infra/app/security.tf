# One security group for each part. The rules between them name a group, not an address range, so
# they stay correct however many tasks are running.

# ---- Load balancer: the only part that the internet can reach, and only from one range

resource "aws_security_group" "alb" {
  name        = "${var.project}-alb"
  description = "Load balancer"
  vpc_id      = aws_vpc.main.id
}

resource "aws_vpc_security_group_ingress_rule" "alb" {
  for_each = { http = 80, https = 443 } # HTTP only redirects to HTTPS

  security_group_id = aws_security_group.alb.id
  description       = "${upper(each.key)} from the allowed range"
  cidr_ipv4         = var.allowed_cidr
  ip_protocol       = "tcp"
  from_port         = each.value
  to_port           = each.value
}

resource "aws_vpc_security_group_egress_rule" "alb" {
  for_each = local.web_services

  security_group_id            = aws_security_group.alb.id
  description                  = "To the ${each.key}"
  referenced_security_group_id = aws_security_group.service[each.key].id
  ip_protocol                  = "tcp"
  from_port                    = each.value.port
  to_port                      = each.value.port
}

# ---- Frontend, backend and worker

resource "aws_security_group" "service" {
  for_each = local.services

  name        = "${var.project}-${each.key}"
  description = "The ${each.key} tasks"
  vpc_id      = aws_vpc.main.id
}

# The worker has no rule here: nothing connects to it.
resource "aws_vpc_security_group_ingress_rule" "service" {
  for_each = local.web_services

  security_group_id            = aws_security_group.service[each.key].id
  description                  = "From the load balancer"
  referenced_security_group_id = aws_security_group.alb.id
  ip_protocol                  = "tcp"
  from_port                    = each.value.port
  to_port                      = each.value.port
}

# To pull images, read secrets and send logs. Those AWS addresses change, so allow any on 443.
#trivy:ignore:AWS-0104
resource "aws_vpc_security_group_egress_rule" "service_https" {
  for_each = local.services

  security_group_id = aws_security_group.service[each.key].id
  description       = "HTTPS to AWS services"
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
}

resource "aws_vpc_security_group_egress_rule" "service_database" {
  for_each = local.database_services

  security_group_id            = aws_security_group.service[each.key].id
  description                  = "To Postgres"
  referenced_security_group_id = aws_security_group.database.id
  ip_protocol                  = "tcp"
  from_port                    = 5432
  to_port                      = 5432
}

# ---- Database

resource "aws_security_group" "database" {
  name        = "${var.project}-database"
  description = "Postgres"
  vpc_id      = aws_vpc.main.id
}

resource "aws_vpc_security_group_ingress_rule" "database" {
  for_each = local.database_services

  security_group_id            = aws_security_group.database.id
  description                  = "From the ${each.key}"
  referenced_security_group_id = aws_security_group.service[each.key].id
  ip_protocol                  = "tcp"
  from_port                    = 5432
  to_port                      = 5432
}
