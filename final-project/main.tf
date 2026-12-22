terraform {
  required_version = ">= 1.5.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
    helm = {
      source  = "hashicorp/helm"
      version = "~> 3.0"
    }
    kubernetes = {
      source  = "hashicorp/kubernetes"
      version = "~> 2.36"
    }
    tls = {
      source  = "hashicorp/tls"
      version = "~> 4.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
  }
}

provider "aws" {
  region = "us-west-2"

  default_tags {
    tags = {
      Project   = "goit-devops"
      Lesson    = "final-project"
      ManagedBy = "terraform"
    }
  }
}

# Kubernetes і Helm працюють із кластером EKS, створеним модулем eks.
# Токен доступу отримується командою aws eks get-token від імені того,
# хто запускає Terraform (творець кластера — адміністратор).
provider "kubernetes" {
  host                   = module.eks.cluster_endpoint
  cluster_ca_certificate = base64decode(module.eks.cluster_certificate_authority)

  exec {
    api_version = "client.authentication.k8s.io/v1beta1"
    command     = "aws"
    args        = ["eks", "get-token", "--cluster-name", module.eks.cluster_name, "--region", "us-west-2"]
  }
}

provider "helm" {
  kubernetes = {
    host                   = module.eks.cluster_endpoint
    cluster_ca_certificate = base64decode(module.eks.cluster_certificate_authority)

    exec = {
      api_version = "client.authentication.k8s.io/v1beta1"
      command     = "aws"
      args        = ["eks", "get-token", "--cluster-name", module.eks.cluster_name, "--region", "us-west-2"]
    }
  }
}

locals {
  cluster_name = "final-project-eks"
}

# Підключаємо модуль S3 та DynamoDB
module "s3_backend" {
  source      = "./modules/s3-backend"
  bucket_name = "vanchenko-goit-devops-tfstate"
  table_name  = "terraform-locks"
}

# Підключаємо модуль VPC (та сама мережа, що й у lesson-5)
module "vpc" {
  source             = "./modules/vpc"
  vpc_cidr_block     = "10.0.0.0/16"
  public_subnets     = ["10.0.1.0/24", "10.0.2.0/24", "10.0.3.0/24"]
  private_subnets    = ["10.0.4.0/24", "10.0.5.0/24", "10.0.6.0/24"]
  availability_zones = ["us-west-2a", "us-west-2b", "us-west-2c"]
  vpc_name           = "final-project-vpc"

  # Теги, за якими Kubernetes знаходить підмережі для Service типу LoadBalancer
  public_subnet_tags = {
    "kubernetes.io/role/elb"                      = "1"
    "kubernetes.io/cluster/${local.cluster_name}" = "shared"
  }
  private_subnet_tags = {
    "kubernetes.io/role/internal-elb"             = "1"
    "kubernetes.io/cluster/${local.cluster_name}" = "shared"
  }
}

# Підключаємо модуль ECR — репозиторій для образу Django
module "ecr" {
  source       = "./modules/ecr"
  ecr_name     = "final-project-django"
  scan_on_push = true
}

# Підключаємо модуль EKS — кластер Kubernetes у створеній VPC
module "eks" {
  source = "./modules/eks"

  cluster_name = local.cluster_name

  # Control plane — у всіх підмережах, вузли — лише в приватних (вихід через NAT)
  cluster_subnet_ids = concat(module.vpc.public_subnet_ids, module.vpc.private_subnet_ids)
  node_subnet_ids    = module.vpc.private_subnet_ids

  # c7i-flex.large: 2 vCPU / 4 ГБ, до 29 подів на вузол, доступний на AWS Free plan.
  # Jenkins, агенти Kaniko та Argo CD не вміщуються у t3.small (11 подів / 2 ГБ).
  node_instance_types = ["c7i-flex.large", "m7i-flex.large"]
  node_desired_size   = 2
  node_min_size       = 2
  node_max_size       = 3
}

# Підключаємо модуль Jenkins — Helm-установка в кластер
module "jenkins" {
  source = "./modules/jenkins"

  cluster_name       = module.eks.cluster_name
  oidc_provider_arn  = module.eks.oidc_provider_arn
  oidc_provider_url  = module.eks.oidc_provider_url
  ecr_repository_url = module.ecr.repository_url

  app_repo_url     = var.app_repo_url
  app_repo_branch  = var.app_repo_branch
  jenkinsfile_path = "final-project/Django/Jenkinsfile"
  gitops_repo_url  = var.gitops_repo_url
  github_username  = var.github_username
  github_token     = var.github_token

  # Диски EBS створює EBS CSI driver — аддон має бути встановлений раніше
  depends_on = [module.eks]
}

# Підключаємо модуль Argo CD — Helm-установка та Application для застосунку
module "argo_cd" {
  source = "./modules/argo_cd"

  gitops_repo_url = var.gitops_repo_url

  depends_on = [module.eks]
}

# Підключаємо модуль RDS — звичайна RDS instance або Aurora Cluster залежно від use_aurora
module "rds" {
  source = "./modules/rds"

  name       = "final-project-db"
  use_aurora = var.use_aurora

  engine         = var.db_engine
  engine_version = var.db_engine_version
  instance_class = var.db_instance_class
  multi_az       = var.db_multi_az

  # Мажорне оновлення версії (напр. 17 → 18) — лише з явним дозволом
  allow_major_version_upgrade = var.db_allow_major_version_upgrade

  db_name  = "django_db"
  username = "django_user"

  vpc_id     = module.vpc.vpc_id
  subnet_ids = module.vpc.private_subnet_ids

  # Доступ до бази — лише зсередини VPC (поди EKS, Jenkins тощо)
  allowed_cidr_blocks = [module.vpc.vpc_cidr_block]

  tags = {
    Lesson = "final-project"
  }
}

# Підключаємо модуль моніторингу — Prometheus + Grafana (kube-prometheus-stack)
module "monitoring" {
  source = "./modules/monitoring"

  depends_on = [module.eks]
}

# ---------- Підключення застосунку до RDS ----------
# Пароль RDS генерує сама AWS і зберігає в Secrets Manager (manage_master_user_password).
# Terraform читає його й кладе параметри підключення в Kubernetes Secret django-db,
# який Helm-чарт django-app підключає через envFrom. У Git пароль не потрапляє.
# У той самий Secret іде і DJANGO_SECRET_KEY.

data "aws_secretsmanager_secret_version" "db" {
  secret_id = module.rds.master_user_secret_arn
}

resource "kubernetes_namespace_v1" "django" {
  metadata {
    name = "django"
  }

  depends_on = [module.eks]
}

# Секретний ключ Django генерує Terraform; у Git і ConfigMap його немає.
resource "random_password" "django_secret_key" {
  length  = 50
  special = false
}

resource "kubernetes_secret_v1" "django_db" {
  metadata {
    name      = "django-db"
    namespace = kubernetes_namespace_v1.django.metadata[0].name
  }

  data = {
    POSTGRES_HOST     = module.rds.endpoint
    POSTGRES_PORT     = tostring(module.rds.port)
    POSTGRES_DB       = module.rds.db_name
    POSTGRES_USER     = module.rds.username
    POSTGRES_PASSWORD = jsondecode(data.aws_secretsmanager_secret_version.db.secret_string)["password"]
    DJANGO_SECRET_KEY = random_password.django_secret_key.result
  }
}
