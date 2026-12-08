# Провайдери, які використовує модуль. Самі провайдери (адреса кластера,
# автентифікація) налаштовуються в кореневому main.tf і передаються сюди.
terraform {
  required_providers {
    helm = {
      source  = "hashicorp/helm"
      version = "~> 3.0"
    }
    kubernetes = {
      source  = "hashicorp/kubernetes"
      version = "~> 2.36"
    }
  }
}
