# ---------- S3 + DynamoDB ----------

output "s3_bucket_name" {
  description = "Ім'я S3-бакета для стейтів"
  value       = module.s3_backend.s3_bucket_name
}

output "s3_bucket_url" {
  description = "URL S3-бакета для стейтів"
  value       = module.s3_backend.s3_bucket_url
}

output "dynamodb_table_name" {
  description = "Ім'я таблиці DynamoDB для блокування стейтів"
  value       = module.s3_backend.dynamodb_table_name
}

# ---------- VPC ----------

output "vpc_id" {
  description = "ID створеної VPC"
  value       = module.vpc.vpc_id
}

output "public_subnet_ids" {
  description = "ID публічних підмереж"
  value       = module.vpc.public_subnet_ids
}

output "private_subnet_ids" {
  description = "ID приватних підмереж"
  value       = module.vpc.private_subnet_ids
}

output "internet_gateway_id" {
  description = "ID Internet Gateway"
  value       = module.vpc.internet_gateway_id
}

output "nat_gateway_id" {
  description = "ID NAT Gateway"
  value       = module.vpc.nat_gateway_id
}

# ---------- ECR ----------

output "ecr_repository_url" {
  description = "URL репозиторію ECR"
  value       = module.ecr.repository_url
}

# ---------- EKS ----------

output "eks_cluster_name" {
  description = "Назва кластера EKS"
  value       = module.eks.cluster_name
}

output "eks_cluster_endpoint" {
  description = "API endpoint кластера EKS"
  value       = module.eks.cluster_endpoint
}

output "eks_kubeconfig_command" {
  description = "Команда для налаштування kubectl"
  value       = "aws eks update-kubeconfig --region us-west-2 --name ${module.eks.cluster_name}"
}

# ---------- Jenkins ----------

output "jenkins_port_forward_command" {
  description = "Доступ до Jenkins (http://localhost:8080)"
  value       = module.jenkins.port_forward_command
}

output "jenkins_admin_username" {
  description = "Логін Jenkins"
  value       = module.jenkins.admin_username
}

output "jenkins_admin_password" {
  description = "Пароль Jenkins: terraform output -raw jenkins_admin_password"
  value       = module.jenkins.admin_password
  sensitive   = true
}

# ---------- Argo CD ----------

output "argocd_port_forward_command" {
  description = "Доступ до Argo CD UI (http://localhost:8081)"
  value       = module.argo_cd.port_forward_command
}

output "argocd_admin_password_command" {
  description = "Початковий пароль користувача admin в Argo CD"
  value       = module.argo_cd.admin_password_command
}

# ---------- RDS / Aurora ----------

output "db_type" {
  description = "Що створено: Aurora Cluster або RDS instance"
  value       = module.rds.is_aurora ? "Aurora Cluster" : "RDS instance"
}

output "db_engine" {
  description = "Рушій і фактична версія"
  value       = "${module.rds.engine} ${module.rds.engine_version}"
}

output "db_endpoint" {
  description = "Адреса для запису (RDS endpoint або writer endpoint Aurora)"
  value       = module.rds.endpoint
}

output "db_reader_endpoint" {
  description = "Адреса для читання (reader endpoint Aurora)"
  value       = module.rds.reader_endpoint
}

output "db_port" {
  description = "Порт БД"
  value       = module.rds.port
}

output "db_master_user_secret_arn" {
  description = "Секрет Secrets Manager з паролем головного користувача"
  value       = module.rds.master_user_secret_arn
}

output "db_parameter_group" {
  description = "DB Parameter Group"
  value       = module.rds.parameter_group_name
}

# ---------- Моніторинг ----------

output "grafana_port_forward_command" {
  description = "Доступ до Grafana (http://localhost:3000)"
  value       = module.monitoring.grafana_port_forward_command
}

output "prometheus_port_forward_command" {
  description = "Доступ до Prometheus (http://localhost:9090)"
  value       = module.monitoring.prometheus_port_forward_command
}

output "grafana_admin_password" {
  description = "Пароль Grafana: terraform output -raw grafana_admin_password"
  value       = module.monitoring.grafana_admin_password
  sensitive   = true
}
