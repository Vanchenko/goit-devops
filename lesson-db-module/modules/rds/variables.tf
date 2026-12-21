# ---------- Основне ----------

variable "name" {
  description = "Базова назва: використовується в ідентифікаторах бази, кластера, груп і тегах"
  type        = string

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{1,40}$", var.name))
    error_message = "name: малі латинські літери, цифри та дефіси, починається з літери, до 41 символу."
  }
}

variable "use_aurora" {
  description = "true — Aurora Cluster (writer + репліки), false — одна звичайна RDS instance"
  type        = bool
  default     = false
}

# ---------- Рушій ----------

variable "engine" {
  description = "Тип БД: postgres або mysql. Для Aurora модуль сам обере aurora-postgresql / aurora-mysql"
  type        = string
  default     = "postgres"

  validation {
    condition     = contains(["postgres", "mysql"], var.engine)
    error_message = "engine: допустимі значення postgres або mysql."
  }
}

variable "engine_version" {
  description = "Версія рушія. Мажорна (\"17\", \"8.0\") — модуль бере найновішу мінорну в AWS і оновлює базу, коли виходить нова; точна (\"17.12\") — фіксує версію"
  type        = string
  default     = "17"
}

variable "allow_major_version_upgrade" {
  description = "Дозволити мажорне оновлення (наприклад, 17 → 18) при зміні engine_version. Без нього AWS відхилить зміну мажорної версії"
  type        = bool
  default     = false
}

variable "auto_minor_version_upgrade" {
  description = "Дозволити AWS самостійно встановлювати мінорні оновлення у вікні обслуговування. false — версією керує лише Terraform (engine_version), без розбіжностей між кодом і базою"
  type        = bool
  default     = false
}

variable "parameter_group_family" {
  description = "Сімейство parameter group (postgres17, aurora-mysql8.0 тощо). null — визначається автоматично за engine і engine_version"
  type        = string
  default     = null
}

# ---------- Обчислення та сховище ----------

variable "instance_class" {
  description = "Клас інстансу. null — db.t4g.micro для RDS, db.t4g.medium для Aurora. Для Aurora Serverless v2 — db.serverless"
  type        = string
  default     = null
}

variable "multi_az" {
  description = "Висока доступність: RDS — standby-репліка в іншій AZ; Aurora — додатковий reader в іншій AZ"
  type        = bool
  default     = false
}

variable "aurora_instance_count" {
  description = "Кількість інстансів Aurora (1 writer + решта readers). null — 1, або 2 при multi_az = true"
  type        = number
  default     = null

  validation {
    condition     = var.aurora_instance_count == null || try(var.aurora_instance_count >= 1 && var.aurora_instance_count <= 15, false)
    error_message = "aurora_instance_count: від 1 до 15."
  }
}

variable "aurora_serverless_v2_scaling" {
  description = "Межі масштабування Aurora Serverless v2 в ACU (застосовується лише при instance_class = db.serverless)"
  type = object({
    min_capacity = number
    max_capacity = number
  })
  default = {
    min_capacity = 0.5
    max_capacity = 2
  }
}

variable "allocated_storage" {
  description = "Розмір диска RDS, ГБ (для Aurora не використовується — сховище масштабується автоматично)"
  type        = number
  default     = 20
}

variable "max_allocated_storage" {
  description = "Межа автоматичного розширення диска RDS, ГБ (0 — вимкнено)"
  type        = number
  default     = 0
}

variable "storage_type" {
  description = "Тип диска RDS: gp3, gp2, io1, io2"
  type        = string
  default     = "gp3"
}

# ---------- Доступ ----------

variable "db_name" {
  description = "Назва бази даних, що створюється при запуску"
  type        = string
  default     = "appdb"
}

variable "username" {
  description = "Логін головного користувача"
  type        = string
  default     = "dbadmin"
}

variable "manage_master_user_password" {
  description = "true — пароль генерує RDS і зберігає в AWS Secrets Manager (рекомендовано); false — використовується var.password"
  type        = bool
  default     = true
}

variable "password" {
  description = "Пароль головного користувача (лише якщо manage_master_user_password = false)"
  type        = string
  default     = null
  sensitive   = true
}

variable "port" {
  description = "Порт БД. null — 5432 для PostgreSQL, 3306 для MySQL"
  type        = number
  default     = null
}

# ---------- Мережа ----------

variable "vpc_id" {
  description = "VPC, у якій створюється Security Group"
  type        = string
}

variable "subnet_ids" {
  description = "Підмережі для DB Subnet Group (зазвичай приватні, мінімум у двох AZ)"
  type        = list(string)

  validation {
    condition     = length(var.subnet_ids) >= 2
    error_message = "subnet_ids: потрібно щонайменше дві підмережі в різних AZ."
  }
}

variable "allowed_cidr_blocks" {
  description = "CIDR-блоки, яким дозволено підключення до порту БД"
  type        = list(string)
  default     = []
}

variable "allowed_security_group_ids" {
  description = "Security Group (наприклад, вузлів EKS), яким дозволено підключення до порту БД"
  type        = list(string)
  default     = []
}

variable "publicly_accessible" {
  description = "Чи видавати базі публічну адресу (у продакшні — false)"
  type        = bool
  default     = false
}

# ---------- Parameter Group ----------

variable "parameters" {
  description = "Параметри DB parameter group. null — базовий набір за типом БД (max_connections, log_statement, work_mem для PostgreSQL)"
  type = list(object({
    name         = string
    value        = string
    apply_method = optional(string, "pending-reboot")
  }))
  default = null
}

variable "cluster_parameters" {
  description = "Параметри cluster parameter group (лише для Aurora)"
  type = list(object({
    name         = string
    value        = string
    apply_method = optional(string, "pending-reboot")
  }))
  default = []
}

# ---------- Резервні копії та життєвий цикл ----------

variable "engine_lifecycle_support" {
  description = "RDS Extended Support після завершення стандартної підтримки версії: open-source-rds-extended-support (платно) або open-source-rds-extended-support-disabled (за замовчуванням). null — значення AWS (увімкнено)"
  type        = string
  default     = "open-source-rds-extended-support-disabled"

  validation {
    condition     = var.engine_lifecycle_support == null || contains(["open-source-rds-extended-support", "open-source-rds-extended-support-disabled"], coalesce(var.engine_lifecycle_support, "x"))
    error_message = "engine_lifecycle_support: open-source-rds-extended-support або open-source-rds-extended-support-disabled."
  }
}

variable "backup_retention_period" {
  description = "Скільки днів зберігати автоматичні бекапи (0 — вимкнено для RDS)"
  type        = number
  default     = 1
}

variable "storage_encrypted" {
  description = "Шифрування сховища (KMS-ключ AWS за замовчуванням)"
  type        = bool
  default     = true
}

variable "deletion_protection" {
  description = "Заборона видалення бази (у продакшні — true)"
  type        = bool
  default     = false
}

variable "skip_final_snapshot" {
  description = "Не створювати фінальний snapshot при видаленні (для навчальних середовищ — true)"
  type        = bool
  default     = true
}

variable "apply_immediately" {
  description = "Застосовувати зміни одразу, а не у вікні обслуговування"
  type        = bool
  default     = true
}

variable "tags" {
  description = "Додаткові теги для всіх ресурсів модуля"
  type        = map(string)
  default     = {}
}
