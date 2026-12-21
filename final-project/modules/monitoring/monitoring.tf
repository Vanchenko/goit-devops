# Моніторинг кластера: Prometheus (збір метрик), Grafana (дашборди),
# kube-state-metrics і node-exporter — одним Helm-чартом kube-prometheus-stack.

resource "random_password" "grafana_admin" {
  length  = 20
  special = false
}

resource "helm_release" "kube_prometheus_stack" {
  name             = "kube-prometheus-stack"
  repository       = "https://prometheus-community.github.io/helm-charts"
  chart            = "kube-prometheus-stack"
  version          = var.chart_version
  namespace        = var.namespace
  create_namespace = true
  timeout          = 900

  values = [
    templatefile("${path.module}/values.yaml", {
      retention = var.prometheus_retention
    }),
    yamlencode({
      grafana = {
        adminUser     = "admin"
        adminPassword = random_password.grafana_admin.result
      }
    }),
  ]
}
