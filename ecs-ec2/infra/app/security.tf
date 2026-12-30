# Tasks share the network of the instance they run on, so they share its security group too. The
# database can only trust "the instances", which includes the frontend. On Fargate every task has
# its own network, so there each part gets its own group.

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
  security_group_id            = aws_security_group.alb.id
  description                  = "To the tasks"
  referenced_security_group_id = aws_security_group.instance.id
  ip_protocol                  = "tcp"
  from_port                    = 32768
  to_port                      = 65535
}

# ---- Instances

resource "aws_security_group" "instance" {
  name        = "${var.project}-instance"
  description = "The instances, and every task on them"
  vpc_id      = aws_vpc.main.id
}

# Each task gets a free port in this range, so two copies can run on one instance.
resource "aws_vpc_security_group_ingress_rule" "instance" {
  security_group_id            = aws_security_group.instance.id
  description                  = "From the load balancer"
  referenced_security_group_id = aws_security_group.alb.id
  ip_protocol                  = "tcp"
  from_port                    = 32768
  to_port                      = 65535
}

# To join the cluster, pull images, read secrets and send logs. Those AWS addresses change, so
# allow any on 443.
#trivy:ignore:AWS-0104
resource "aws_vpc_security_group_egress_rule" "instance_https" {
  security_group_id = aws_security_group.instance.id
  description       = "HTTPS to AWS services"
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
}

resource "aws_vpc_security_group_egress_rule" "instance_database" {
  security_group_id            = aws_security_group.instance.id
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
  security_group_id            = aws_security_group.database.id
  description                  = "From the instances"
  referenced_security_group_id = aws_security_group.instance.id
  ip_protocol                  = "tcp"
  from_port                    = 5432
  to_port                      = 5432
}
