variable "namespace" {
  description = "Namespace для Jenkins"
  type        = string
  default     = "jenkins"
}

variable "chart_version" {
  description = "Версія Helm-чарта jenkins (null — остання)"
  type        = string
  default     = null
}

variable "cluster_name" {
  description = "Назва кластера EKS (для команд у виводах)"
  type        = string
}

variable "oidc_provider_arn" {
  description = "ARN OIDC-провайдера кластера (IRSA)"
  type        = string
}

variable "oidc_provider_url" {
  description = "URL OIDC-провайдера без https://"
  type        = string
}

variable "ecr_repository_url" {
  description = "URL репозиторію ECR, куди pipeline пушить образ"
  type        = string
}

variable "app_repo_url" {
  description = "Git-репозиторій із кодом застосунку та Jenkinsfile"
  type        = string
}

variable "app_repo_branch" {
  description = "Гілка, з якої Jenkins бере Jenkinsfile і код"
  type        = string
}

variable "jenkinsfile_path" {
  description = "Шлях до Jenkinsfile всередині репозиторію"
  type        = string
}

variable "gitops_repo_url" {
  description = "Git-репозиторій із Helm-чартом, у якому pipeline оновлює тег образу"
  type        = string
}

variable "github_username" {
  description = "Логін GitHub для push у gitops-репозиторій"
  type        = string
}

variable "github_token" {
  description = "GitHub Personal Access Token (право Contents: write на gitops-репозиторій)"
  type        = string
  sensitive   = true
}

variable "storage_size" {
  description = "Розмір диска для домашнього каталогу Jenkins"
  type        = string
  default     = "8Gi"
}
