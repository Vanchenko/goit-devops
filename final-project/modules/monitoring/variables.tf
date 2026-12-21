variable "namespace" {
  description = "Namespace для Prometheus і Grafana"
  type        = string
  default     = "monitoring"
}

variable "chart_version" {
  description = "Версія Helm-чарта kube-prometheus-stack (null — остання)"
  type        = string
  default     = null
}

variable "prometheus_retention" {
  description = "Скільки зберігати метрики в Prometheus"
  type        = string
  default     = "2d"
}
