variable "github_username" {
  description = "Логін GitHub (потрібен модулю jenkins)"
  type        = string
  default     = "Vanchenko"
}

variable "github_token" {
  description = "GitHub Personal Access Token з правом запису в gitops-репозиторій (потрібен модулю jenkins)"
  type        = string
  default     = ""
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
  default     = "lesson-db-module"
}

variable "gitops_repo_url" {
  description = "Репозиторій з Helm-чартом, за яким стежить Argo CD (Jenkins пушить у main)"
  type        = string
  default     = "https://github.com/Vanchenko/goit-devops-gitops.git"
}

# ---------- База даних (модуль rds) ----------

variable "use_aurora" {
  description = "true — Aurora Cluster, false — звичайна RDS instance"
  type        = bool
  default     = false
}

variable "db_engine" {
  description = "Тип БД: postgres або mysql"
  type        = string
  default     = "postgres"
}

variable "db_engine_version" {
  description = "Версія рушія (можна лише мажорну: \"17\" для PostgreSQL, \"8.0\" для MySQL)"
  type        = string
  default     = "17"
}

variable "db_instance_class" {
  description = "Клас інстансу БД (null — db.t4g.micro для RDS, db.t4g.medium для Aurora)"
  type        = string
  default     = null
}

variable "db_multi_az" {
  description = "Multi-AZ: standby для RDS або додатковий reader для Aurora"
  type        = bool
  default     = false
}

variable "db_allow_major_version_upgrade" {
  description = "Дозволити мажорне оновлення бази при зміні db_engine_version (напр. 17 → 18)"
  type        = bool
  default     = false
}
