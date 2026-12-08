# ---------- IAM-роль для Jenkins (IRSA) ----------
# Агенти Jenkins (Kaniko) працюють від ServiceAccount jenkins/jenkins
# і через цю роль отримують право пушити образи в ECR.

resource "aws_iam_role" "jenkins" {
  name = "${var.cluster_name}-jenkins-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Federated = var.oidc_provider_arn }
      Action    = "sts:AssumeRoleWithWebIdentity"
      Condition = {
        StringEquals = {
          "${var.oidc_provider_url}:sub" = "system:serviceaccount:${var.namespace}:jenkins"
          "${var.oidc_provider_url}:aud" = "sts.amazonaws.com"
        }
      }
    }]
  })
}

resource "aws_iam_role_policy_attachment" "jenkins_ecr" {
  role       = aws_iam_role.jenkins.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonEC2ContainerRegistryPowerUser"
}

# ---------- Kubernetes: namespace, StorageClass, секрет GitHub ----------

resource "kubernetes_namespace_v1" "jenkins" {
  metadata {
    name = var.namespace
  }
}

# StorageClass gp3 за замовчуванням — у ньому Jenkins отримає свій диск EBS
resource "kubernetes_storage_class_v1" "gp3" {
  metadata {
    name = "gp3"
    annotations = {
      "storageclass.kubernetes.io/is-default-class" = "true"
    }
  }

  storage_provisioner    = "ebs.csi.aws.com"
  reclaim_policy         = "Delete"
  volume_binding_mode    = "WaitForFirstConsumer"
  allow_volume_expansion = true

  parameters = {
    type      = "gp3"
    encrypted = "true"
  }
}

# Токен GitHub — у Secret; Jenkins (JCasC) читає його як ${jenkins-github-token}
resource "kubernetes_secret_v1" "github" {
  metadata {
    name      = "jenkins-github"
    namespace = kubernetes_namespace_v1.jenkins.metadata[0].name
  }

  data = {
    token = var.github_token
  }
}

resource "random_password" "admin" {
  length  = 20
  special = false
}

# ---------- Helm release ----------

resource "helm_release" "jenkins" {
  name       = "jenkins"
  repository = "https://charts.jenkins.io"
  chart      = "jenkins"
  version    = var.chart_version
  namespace  = kubernetes_namespace_v1.jenkins.metadata[0].name

  # Встановлення плагінів при першому старті триває кілька хвилин
  timeout = 1200

  values = [
    templatefile("${path.module}/values.yaml", {
      ecr_repository_url = var.ecr_repository_url
      app_repo_url       = var.app_repo_url
      app_repo_branch    = var.app_repo_branch
      jenkinsfile_path   = var.jenkinsfile_path
      gitops_repo_url    = var.gitops_repo_url
      github_username    = var.github_username
      jenkins_role_arn   = aws_iam_role.jenkins.arn
      storage_size       = var.storage_size
    }),
    yamlencode({
      controller = {
        admin = {
          username = "admin"
          password = random_password.admin.result
        }
      }
    }),
  ]

  depends_on = [
    kubernetes_storage_class_v1.gp3,
    kubernetes_secret_v1.github,
    aws_iam_role_policy_attachment.jenkins_ecr,
  ]
}
