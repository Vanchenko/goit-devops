# ---------- Argo CD ----------

resource "helm_release" "argo_cd" {
  name             = "argo-cd"
  repository       = "https://argoproj.github.io/argo-helm"
  chart            = "argo-cd"
  version          = var.chart_version
  namespace        = var.namespace
  create_namespace = true
  timeout          = 900

  values = [file("${path.module}/values.yaml")]
}

# ---------- Applications і repositories (локальний чарт ./charts) ----------
# Ставиться після Argo CD, бо використовує його CRD (Application).

resource "helm_release" "argo_apps" {
  name      = "argo-apps"
  chart     = "${path.module}/charts"
  namespace = var.namespace

  values = [
    yamlencode({
      repositories = [
        {
          name = "gitops"
          url  = var.gitops_repo_url
        }
      ]

      applications = [
        # Django-застосунок: Helm-чарт із gitops-репозиторію.
        # Jenkins оновлює в ньому тег образу — Argo CD синхронізує кластер.
        {
          name           = var.app_name
          namespace      = var.app_namespace
          repoURL        = var.gitops_repo_url
          targetRevision = var.gitops_target_revision
          path           = var.app_chart_path
          helm = {
            valueFiles = ["values.yaml"]
          }
        },
        # Metrics Server — потрібен HPA застосунку
        {
          name           = "metrics-server"
          namespace      = "kube-system"
          repoURL        = "https://kubernetes-sigs.github.io/metrics-server/"
          chart          = "metrics-server"
          targetRevision = "3.12.2"
        },
      ]
    })
  ]

  depends_on = [helm_release.argo_cd]
}
