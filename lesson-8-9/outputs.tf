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

output "jenkins_url_command" {
  description = "Адреса Jenkins: виконайте команду, відкрийте http://<адреса>:8080"
  value       = module.jenkins.url_command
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

output "argocd_url_command" {
  description = "Адреса Argo CD UI: виконайте команду, відкрийте http://<адреса>"
  value       = module.argo_cd.url_command
}

output "argocd_admin_password_command" {
  description = "Початковий пароль користувача admin в Argo CD"
  value       = module.argo_cd.admin_password_command
}
