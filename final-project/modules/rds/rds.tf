# Звичайна RDS instance — створюється, коли use_aurora = false.

resource "aws_db_instance" "this" {
  count = var.use_aurora ? 0 : 1

  identifier     = var.name
  engine         = local.engine
  engine_version = local.engine_version
  instance_class = local.instance_class
  port           = local.port

  allocated_storage     = var.allocated_storage
  max_allocated_storage = var.max_allocated_storage > 0 ? var.max_allocated_storage : null
  storage_type          = var.storage_type
  storage_encrypted     = var.storage_encrypted

  db_name                     = var.db_name
  username                    = var.username
  manage_master_user_password = var.manage_master_user_password ? true : null
  password                    = var.manage_master_user_password ? null : var.password

  db_subnet_group_name   = aws_db_subnet_group.this.name
  vpc_security_group_ids = [aws_security_group.this.id]
  parameter_group_name   = aws_db_parameter_group.this.name
  publicly_accessible    = var.publicly_accessible
  multi_az               = var.multi_az

  backup_retention_period    = var.backup_retention_period
  deletion_protection        = var.deletion_protection
  skip_final_snapshot        = var.skip_final_snapshot
  final_snapshot_identifier  = var.skip_final_snapshot ? null : "${var.name}-final"
  apply_immediately          = var.apply_immediately
  copy_tags_to_snapshot      = true
  engine_lifecycle_support   = var.engine_lifecycle_support

  # Версією керує Terraform: engine_version із data source + явний дозвіл на мажорне оновлення.
  # Нова parameter group (create_before_destroy) і нова версія застосовуються одним викликом API.
  auto_minor_version_upgrade  = var.auto_minor_version_upgrade
  allow_major_version_upgrade = var.allow_major_version_upgrade

  tags = local.tags

  lifecycle {
    precondition {
      condition     = var.manage_master_user_password || var.password != null
      error_message = "Вкажіть password або залиште manage_master_user_password = true."
    }
  }
}
