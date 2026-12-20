output "namespace" {
  description = "Namespace Argo CD"
  value       = var.namespace
}

output "url_command" {
  description = "Команда, що виводить адресу Argo CD UI (LoadBalancer)"
  value       = "kubectl -n ${var.namespace} get svc argo-cd-argocd-server -o jsonpath='{.status.loadBalancer.ingress[0].hostname}'"
}

output "admin_password_command" {
  description = "Команда, що виводить початковий пароль користувача admin"
  value       = "kubectl -n ${var.namespace} get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d"
}

output "application_name" {
  description = "Назва Argo CD Application застосунку"
  value       = var.app_name
}
