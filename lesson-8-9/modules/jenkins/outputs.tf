output "namespace" {
  description = "Namespace Jenkins"
  value       = var.namespace
}

output "admin_username" {
  description = "Логін адміністратора Jenkins"
  value       = "admin"
}

output "admin_password" {
  description = "Пароль адміністратора Jenkins (terraform output -raw jenkins_admin_password)"
  value       = random_password.admin.result
  sensitive   = true
}

output "url_command" {
  description = "Команда, що виводить адресу Jenkins (LoadBalancer)"
  value       = "kubectl -n ${var.namespace} get svc jenkins -o jsonpath='{.status.loadBalancer.ingress[0].hostname}'"
}

output "jenkins_role_arn" {
  description = "IAM-роль, з якою агенти Jenkins пушать образи в ECR"
  value       = aws_iam_role.jenkins.arn
}
