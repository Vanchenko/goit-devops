# Aurora Cluster + writer (і за потреби readers) — створюється, коли use_aurora = true.

locals {
  aurora_instance_count = var.use_aurora ? coalesce(var.aurora_instance_count, var.multi_az ? 2 : 1) : 0
  aurora_serverless     = local.instance_class == "db.serverless"
}

# Параметри рівня кластера (спільні для всіх інстансів Aurora)
resource "aws_rds_cluster_parameter_group" "this" {
  count = var.use_aurora ? 1 : 0

  name_prefix = "${var.name}-cluster-"
  family      = local.family
  description = "Cluster parameters for ${var.name} (${local.engine})"

  dynamic "parameter" {
    for_each = var.cluster_parameters
    content {
      name         = parameter.value.name
      value        = parameter.value.value
      apply_method = parameter.value.apply_method
    }
  }

  tags = local.tags

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_rds_cluster" "this" {
  count = var.use_aurora ? 1 : 0

  cluster_identifier = var.name
  engine             = local.engine
  engine_version     = local.engine_version
  port               = local.port

  database_name               = var.db_name
  master_username             = var.username
  manage_master_user_password = var.manage_master_user_password ? true : null
  master_password             = var.manage_master_user_password ? null : var.password

  db_subnet_group_name            = aws_db_subnet_group.this.name
  vpc_security_group_ids          = [aws_security_group.this.id]
  db_cluster_parameter_group_name = aws_rds_cluster_parameter_group.this[0].name
  storage_encrypted               = var.storage_encrypted

  # Aurora Serverless v2: межі масштабування в ACU
  dynamic "serverlessv2_scaling_configuration" {
    for_each = local.aurora_serverless ? [var.aurora_serverless_v2_scaling] : []
    content {
      min_capacity = serverlessv2_scaling_configuration.value.min_capacity
      max_capacity = serverlessv2_scaling_configuration.value.max_capacity
    }
  }

  backup_retention_period   = max(var.backup_retention_period, 1) # Aurora вимагає щонайменше 1 день
  deletion_protection       = var.deletion_protection
  skip_final_snapshot       = var.skip_final_snapshot
  final_snapshot_identifier = var.skip_final_snapshot ? null : "${var.name}-final"
  apply_immediately         = var.apply_immediately
  copy_tags_to_snapshot     = true
  engine_lifecycle_support  = var.engine_lifecycle_support

  # Мажорне оновлення кластера: дозвіл + parameter group для інстансів нової версії
  allow_major_version_upgrade      = var.allow_major_version_upgrade
  db_instance_parameter_group_name = var.allow_major_version_upgrade ? aws_db_parameter_group.this.name : null

  tags = local.tags

  lifecycle {
    precondition {
      condition     = var.manage_master_user_password || var.password != null
      error_message = "Вкажіть password або залиште manage_master_user_password = true."
    }
  }
}

# Інстанси кластера: перший стає writer, решта — readers
resource "aws_rds_cluster_instance" "this" {
  count = local.aurora_instance_count

  identifier         = "${var.name}-${count.index + 1}"
  cluster_identifier = aws_rds_cluster.this[0].id
  engine             = aws_rds_cluster.this[0].engine
  engine_version     = aws_rds_cluster.this[0].engine_version
  instance_class     = local.instance_class

  db_subnet_group_name       = aws_db_subnet_group.this.name
  db_parameter_group_name    = aws_db_parameter_group.this.name
  publicly_accessible        = var.publicly_accessible
  apply_immediately          = var.apply_immediately
  auto_minor_version_upgrade = var.auto_minor_version_upgrade

  # Кожен наступний інстанс — у наступній AZ підмереж (Aurora розподіляє сама,
  # promotion_tier визначає порядок переходу в writer при збої)
  promotion_tier = count.index

  tags = merge(local.tags, { Name = "${var.name}-${count.index + 1}" })
}
