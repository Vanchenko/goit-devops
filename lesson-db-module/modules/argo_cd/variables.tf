variable "namespace" {
  description = "Namespace для Argo CD"
  type        = string
  default     = "argocd"
}

variable "chart_version" {
  description = "Версія Helm-чарта argo-cd (null — остання)"
  type        = string
  default     = null
}

variable "gitops_repo_url" {
  description = "Git-репозиторій із Helm-чартом застосунку, за яким стежить Argo CD"
  type        = string
}

variable "gitops_target_revision" {
  description = "Гілка gitops-репозиторію"
  type        = string
  default     = "main"
}

variable "app_name" {
  description = "Назва Argo CD Application (і Helm-релізу застосунку)"
  type        = string
  default     = "django-app"
}

variable "app_chart_path" {
  description = "Шлях до Helm-чарта всередині gitops-репозиторію"
  type        = string
  default     = "charts/django-app"
}

variable "app_namespace" {
  description = "Namespace, у який Argo CD розгортає застосунок"
  type        = string
  default     = "django"
}
