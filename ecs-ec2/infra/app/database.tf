resource "aws_db_subnet_group" "main" {
  name       = var.project
  subnet_ids = [for subnet in aws_subnet.private : subnet.id]
}

resource "aws_db_instance" "main" {
  identifier     = var.project
  engine         = "postgres"
  engine_version = "18.7" # same major version as sample-app/compose.yaml
  instance_class = "db.t4g.micro"

  allocated_storage = 20 # GB, the smallest gp3 volume
  storage_type      = "gp3"
  storage_encrypted = true

  db_name             = "app"
  username            = "app"
  password_wo         = ephemeral.aws_secretsmanager_secret_version.password.secret_string
  password_wo_version = local.password_version

  db_subnet_group_name   = aws_db_subnet_group.main.name
  vpc_security_group_ids = [aws_security_group.database.id]
  publicly_accessible    = false

  # One database, without a standby or backups: the cheap version. ecs-fargate shows the other one.
  multi_az                = false
  backup_retention_period = 0

  # Lets "make down" delete everything. For data you want to keep, turn deletion protection on and
  # take a final snapshot.
  skip_final_snapshot = true
  deletion_protection = false

  # Keep the pinned version. Otherwise AWS may upgrade it, and Terraform would see a change.
  auto_minor_version_upgrade = false
}

# ---- Password
#
# "Ephemeral" values and "_wo" (write-only) arguments exist only while Terraform runs, so the
# password is never in the state file. Secrets Manager is the only place that keeps it.
#
# Terraform makes a new random value on every run, but only stores it when the version below
# changes. The database then reads it back from Secrets Manager, so the two always match.

locals {
  password_version = 1 # raise by one to change the password
}

ephemeral "random_password" "database" {
  length  = 40
  special = false # it becomes part of a URL, where symbols would need escaping
}

# With no recovery period, "make down" frees the name at once and "make up" can use it again.
resource "aws_secretsmanager_secret" "password" {
  name                    = "${var.project}/database-password"
  recovery_window_in_days = 0
}

resource "aws_secretsmanager_secret_version" "password" {
  secret_id                = aws_secretsmanager_secret.password.id
  secret_string_wo         = ephemeral.random_password.database.result
  secret_string_wo_version = local.password_version
}

ephemeral "aws_secretsmanager_secret_version" "password" {
  secret_id  = aws_secretsmanager_secret.password.id
  version_id = aws_secretsmanager_secret_version.password.version_id
}

# The app reads one setting that holds the whole address, so store it in that form.
resource "aws_secretsmanager_secret" "database_url" {
  name                    = "${var.project}/database-url"
  recovery_window_in_days = 0
}

resource "aws_secretsmanager_secret_version" "database_url" {
  secret_id = aws_secretsmanager_secret.database_url.id
  secret_string_wo = format("postgres://%s:%s@%s/%s",
    aws_db_instance.main.username,
    ephemeral.aws_secretsmanager_secret_version.password.secret_string,
    aws_db_instance.main.endpoint, # host and port
    aws_db_instance.main.db_name,
  )
  secret_string_wo_version = local.password_version
}
