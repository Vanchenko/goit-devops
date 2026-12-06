variable "cluster_name" {
  description = "Назва кластера EKS"
  type        = string
}

variable "cluster_version" {
  description = "Версія Kubernetes (null — версія за замовчуванням в AWS)"
  type        = string
  default     = null
}

variable "cluster_subnet_ids" {
  description = "Підмережі для control plane кластера"
  type        = list(string)
}

variable "node_subnet_ids" {
  description = "Підмережі для робочих вузлів (зазвичай приватні)"
  type        = list(string)
}

variable "node_instance_types" {
  description = "Типи EC2-інстансів для вузлів"
  type        = list(string)
  default     = ["t3.small"]
}

variable "node_disk_size" {
  description = "Розмір диска вузла, ГБ"
  type        = number
  default     = 20
}

variable "node_desired_size" {
  description = "Бажана кількість вузлів"
  type        = number
  default     = 2
}

variable "node_min_size" {
  description = "Мінімальна кількість вузлів"
  type        = number
  default     = 2
}

variable "node_max_size" {
  description = "Максимальна кількість вузлів"
  type        = number
  default     = 3
}
