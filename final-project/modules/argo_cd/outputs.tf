output "namespace" {
  description = "Namespace Argo CD"
  value       = var.namespace
}

output "port_forward_command" {
  description = "Доступ до Argo CD UI: виконайте команду і відкрийте http://localhost:8081"
  value       = "kubectl port-forward svc/argocd-server 8081:443 -n ${var.namespace}"
}

output "admin_password_command" {
  description = "Команда, що виводить початковий пароль користувача admin"
  value       = "kubectl -n ${var.namespace} get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d"
}

output "application_name" {
  description = "Назва Argo CD Application застосунку"
  value       = var.app_name
}
