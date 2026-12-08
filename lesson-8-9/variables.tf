variable "github_username" {
  description = "Логін GitHub"
  type        = string
}

variable "github_token" {
  description = "GitHub Personal Access Token з правом запису в gitops-репозиторій"
  type        = string
  sensitive   = true
}

variable "app_repo_url" {
  description = "Репозиторій з кодом Django, Dockerfile і Jenkinsfile"
  type        = string
  default     = "https://github.com/Vanchenko/goit-devops.git"
}

variable "app_repo_branch" {
  description = "Гілка репозиторію з Jenkinsfile"
  type        = string
  default     = "lesson-8-9"
}

variable "gitops_repo_url" {
  description = "Репозиторій з Helm-чартом, за яким стежить Argo CD (Jenkins пушить у main)"
  type        = string
  default     = "https://github.com/Vanchenko/goit-devops-gitops.git"
}
