# Спільні ресурси для обох режимів (RDS і Aurora):
# вибір рушія та версії, DB Subnet Group, Security Group, DB Parameter Group.

locals {
  # Рушій AWS: postgres / mysql або aurora-postgresql / aurora-mysql
  engine = var.use_aurora ? (var.engine == "postgres" ? "aurora-postgresql" : "aurora-mysql") : var.engine

  port = coalesce(var.port, var.engine == "postgres" ? 5432 : 3306)

  instance_class = coalesce(var.instance_class, var.use_aurora ? "db.t4g.medium" : "db.t4g.micro")

  engine_version = data.aws_rds_engine_version.this.version_actual
  family         = coalesce(var.parameter_group_family, data.aws_rds_engine_version.this.parameter_group_family)

  # Базові параметри: для PostgreSQL — max_connections, log_statement, work_mem;
  # для MySQL аналоги — max_connections, general_log, sort_buffer_size.
  default_parameters = {
    postgres = [
      { name = "max_connections", value = "100", apply_method = "pending-reboot" },
      { name = "log_statement", value = "ddl", apply_method = "immediate" },
      { name = "work_mem", value = "4096", apply_method = "immediate" }, # 4 МБ (значення в КБ)
    ]
    mysql = [
      { name = "max_connections", value = "100", apply_method = "immediate" },
      { name = "general_log", value = "0", apply_method = "immediate" },
      { name = "sort_buffer_size", value = "262144", apply_method = "immediate" }, # 256 КБ
    ]
  }
  parameters = var.parameters != null ? var.parameters : local.default_parameters[var.engine]

  tags = merge({ Name = var.name, ManagedBy = "terraform" }, var.tags)
}

# Актуальна версія рушія та сімейство parameter group.
# Дозволяє вказувати лише мажорну версію ("17", "8.0").
data "aws_rds_engine_version" "this" {
  engine  = local.engine
  version = var.engine_version
  latest  = true
}

# ---------- DB Subnet Group ----------

resource "aws_db_subnet_group" "this" {
  name        = "${var.name}-subnet-group"
  description = "Subnets for ${var.name} database"
  subnet_ids  = var.subnet_ids

  tags = local.tags
}

# ---------- Security Group ----------

resource "aws_security_group" "this" {
  name        = "${var.name}-db-sg"
  description = "Access to ${var.name} database port"
  vpc_id      = var.vpc_id

  tags = merge(local.tags, { Name = "${var.name}-db-sg" })
}

resource "aws_vpc_security_group_ingress_rule" "cidr" {
  for_each = toset(var.allowed_cidr_blocks)

  security_group_id = aws_security_group.this.id
  description       = "DB access from ${each.value}"
  ip_protocol       = "tcp"
  from_port         = local.port
  to_port           = local.port
  cidr_ipv4         = each.value
}

resource "aws_vpc_security_group_ingress_rule" "sg" {
  for_each = toset(var.allowed_security_group_ids)

  security_group_id            = aws_security_group.this.id
  description                  = "DB access from ${each.value}"
  ip_protocol                  = "tcp"
  from_port                    = local.port
  to_port                      = local.port
  referenced_security_group_id = each.value
}

# Правил egress немає навмисно: базі не потрібні вихідні з'єднання, а відповіді на
# дозволені вхідні запити Security Group пропускає автоматично (stateful).
# Terraform при створенні SG видаляє стандартне правило AWS «allow all outbound».

# ---------- DB Parameter Group ----------
# Використовується і звичайною RDS instance, і кожним інстансом Aurora.

resource "aws_db_parameter_group" "this" {
  name_prefix = "${var.name}-"
  family      = local.family
  description = "Parameters for ${var.name} (${local.engine})"

  dynamic "parameter" {
    for_each = local.parameters
    content {
      name         = parameter.value.name
      value        = parameter.value.value
      apply_method = parameter.value.apply_method
    }
  }

  tags = local.tags

  # Нова група створюється до видалення старої — база не лишається без групи
  lifecycle {
    create_before_destroy = true
  }
}
