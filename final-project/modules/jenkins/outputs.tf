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

output "port_forward_command" {
  description = "Доступ до Jenkins: виконайте команду і відкрийте http://localhost:8080"
  value       = "kubectl port-forward svc/jenkins 8080:8080 -n ${var.namespace}"
}

output "jenkins_role_arn" {
  description = "IAM-роль, з якою агенти Jenkins пушать образи в ECR"
  value       = aws_iam_role.jenkins.arn
}
