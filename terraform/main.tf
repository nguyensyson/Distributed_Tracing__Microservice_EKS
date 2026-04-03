terraform {
  required_version = ">= 1.5.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
    helm = {
      source  = "hashicorp/helm"
      version = "~> 2.12"
    }
    kubernetes = {
      source  = "hashicorp/kubernetes"
      version = "~> 2.27"
    }
    tls = {
      source  = "hashicorp/tls"
      version = "~> 4.0"
    }
  }
}

provider "aws" {
  region = var.aws_region

  default_tags {
    tags = local.common_tags
  }
}

locals {
  cluster_name = "${var.project_name}-eks"

  common_tags = merge(
    {
      Project     = var.project_name
      Environment = var.environment
      ManagedBy   = "terraform"
    },
    var.tags
  )
}

# ─────────────────────────────────────────────
# 1. VPC
# ─────────────────────────────────────────────
module "vpc" {
  source = "./modules/vpc"

  project_name         = var.project_name
  vpc_cidr             = var.vpc_cidr
  availability_zones   = var.availability_zones
  public_subnet_cidrs  = var.public_subnet_cidrs
  private_subnet_cidrs = var.private_subnet_cidrs
  tags                 = local.common_tags
}

# ─────────────────────────────────────────────
# 2. EKS Cluster (needs VPC subnets + IAM roles)
#    We create EKS before IAM IRSA roles because
#    IRSA roles need the OIDC provider ARN/URL
#    which is only available after cluster creation.
#    So we split IAM into two logical passes:
#      - cluster/node roles  → passed into EKS
#      - IRSA roles          → created after EKS (in iam module, fed by eks outputs)
# ─────────────────────────────────────────────

# Bootstrap IAM roles that EKS itself needs (cluster + node roles).
# The iam module creates ALL roles in one pass; IRSA roles depend on
# oidc_provider_arn which comes from the eks module, so we pass
# placeholder-safe values and rely on Terraform's dependency graph.
# Bootstrap IAM roles that EKS needs (cluster + node roles). No OIDC dependency.
module "iam" {
  source = "./modules/iam"

  project_name = var.project_name
  tags         = local.common_tags
}

module "eks" {
  source = "./modules/eks"

  project_name       = var.project_name
  cluster_name       = local.cluster_name
  kubernetes_version = var.kubernetes_version
  cluster_role_arn   = module.iam.eks_cluster_role_arn
  node_role_arn      = module.iam.eks_node_role_arn
  private_subnet_ids = module.vpc.private_subnet_ids
  node_instance_type = var.node_instance_type
  node_desired_size  = var.node_desired_size
  node_min_size      = var.node_min_size
  node_max_size      = var.node_max_size
  aws_region         = var.aws_region
  tags               = local.common_tags

  depends_on = [module.vpc, module.iam]
}

# IRSA roles require OIDC provider from EKS — created after cluster is up.
module "iam_irsa" {
  source = "./modules/iam_irsa"

  project_name      = var.project_name
  oidc_provider_arn = module.eks.oidc_provider_arn
  oidc_provider_url = module.eks.oidc_provider_url
  tags              = local.common_tags
}

# ─────────────────────────────────────────────
# 3. Add-ons (ALB Controller, ADOT, AMP)
#    Depends on EKS being ready and IAM IRSA roles
# ─────────────────────────────────────────────
module "addons" {
  source = "./modules/addons"

  project_name            = var.project_name
  aws_region              = var.aws_region
  cluster_name            = module.eks.cluster_name
  cluster_endpoint        = module.eks.cluster_endpoint
  cluster_ca_certificate  = module.eks.cluster_ca_certificate
  adot_collector_role_arn = module.iam_irsa.adot_collector_role_arn
  alb_controller_role_arn = module.iam_irsa.alb_controller_role_arn
  vpc_id                  = module.vpc.vpc_id
  tags                    = local.common_tags
}
