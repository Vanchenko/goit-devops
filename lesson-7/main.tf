terraform {
  required_version = ">= 1.5.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}

provider "aws" {
  region = "us-west-2"

  default_tags {
    tags = {
      Project   = "goit-devops"
      Lesson    = "lesson-7"
      ManagedBy = "terraform"
    }
  }
}

locals {
  cluster_name = "lesson-7-eks"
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
  vpc_name           = "lesson-7-vpc"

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
  ecr_name     = "lesson-7-django"
  scan_on_push = true
}

# Підключаємо модуль EKS — кластер Kubernetes у створеній VPC
module "eks" {
  source = "./modules/eks"

  cluster_name = local.cluster_name

  # Control plane — у всіх підмережах, вузли — лише в приватних (вихід через NAT)
  cluster_subnet_ids = concat(module.vpc.public_subnet_ids, module.vpc.private_subnet_ids)
  node_subnet_ids    = module.vpc.private_subnet_ids

  node_instance_types = ["t3.small"]
  node_desired_size   = 2
  node_min_size       = 2
  node_max_size       = 3
}
