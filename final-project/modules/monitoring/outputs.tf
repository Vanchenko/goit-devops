output "namespace" {
  description = "Namespace моніторингу"
  value       = var.namespace
}

output "grafana_port_forward_command" {
  description = "Доступ до Grafana: виконайте команду і відкрийте http://localhost:3000"
  value       = "kubectl port-forward svc/grafana 3000:80 -n ${var.namespace}"
}

output "prometheus_port_forward_command" {
  description = "Доступ до Prometheus: виконайте команду і відкрийте http://localhost:9090"
  value       = "kubectl port-forward svc/prometheus-stack-prometheus 9090:9090 -n ${var.namespace}"
}

output "grafana_admin_username" {
  description = "Логін Grafana"
  value       = "admin"
}

output "grafana_admin_password" {
  description = "Пароль Grafana (terraform output -raw grafana_admin_password)"
  value       = random_password.grafana_admin.result
  sensitive   = true
}
