output "is_aurora" {
  description = "true — створено Aurora Cluster, false — звичайну RDS instance"
  value       = length(aws_rds_cluster.this) > 0
}

output "engine" {
  description = "Рушій AWS (postgres, mysql, aurora-postgresql, aurora-mysql)"
  value       = local.engine
}

output "engine_version" {
  description = "Фактична версія рушія"
  value       = local.engine_version
}

output "endpoint" {
  description = "Адреса для запису: RDS endpoint або writer endpoint кластера Aurora"
  value       = var.use_aurora ? aws_rds_cluster.this[0].endpoint : aws_db_instance.this[0].address
}

output "reader_endpoint" {
  description = "Адреса для читання: reader endpoint Aurora (для RDS — той самий, що endpoint)"
  value       = var.use_aurora ? aws_rds_cluster.this[0].reader_endpoint : aws_db_instance.this[0].address
}

output "port" {
  description = "Порт БД"
  value       = var.use_aurora ? aws_rds_cluster.this[0].port : aws_db_instance.this[0].port
}

output "db_name" {
  description = "Назва бази даних"
  value       = var.db_name
}

output "username" {
  description = "Логін головного користувача"
  value       = var.username
}

output "master_user_secret_arn" {
  description = "ARN секрету в Secrets Manager з паролем (якщо manage_master_user_password = true)"
  value = var.manage_master_user_password ? (
    var.use_aurora
    ? aws_rds_cluster.this[0].master_user_secret[0].secret_arn
    : aws_db_instance.this[0].master_user_secret[0].secret_arn
  ) : null
}

output "security_group_id" {
  description = "ID Security Group бази"
  value       = aws_security_group.this.id
}

output "subnet_group_name" {
  description = "Назва DB Subnet Group"
  value       = aws_db_subnet_group.this.name
}

output "parameter_group_name" {
  description = "Назва DB Parameter Group"
  value       = aws_db_parameter_group.this.name
}

output "cluster_parameter_group_name" {
  description = "Назва cluster parameter group (лише Aurora)"
  value       = var.use_aurora ? aws_rds_cluster_parameter_group.this[0].name : null
}

output "instance_identifiers" {
  description = "Ідентифікатори створених інстансів БД"
  value       = var.use_aurora ? aws_rds_cluster_instance.this[*].identifier : aws_db_instance.this[*].identifier
}
