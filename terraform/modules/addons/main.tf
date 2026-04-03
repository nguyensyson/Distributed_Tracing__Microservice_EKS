locals {
  common_tags = merge(
    { Project = var.project_name },
    var.tags
  )
}

# ─────────────────────────────────────────────
# Data source — EKS auth token for Helm/kubectl
# ─────────────────────────────────────────────
data "aws_eks_cluster_auth" "main" {
  name = var.cluster_name
}

# ─────────────────────────────────────────────
# Providers scoped to this module
# ─────────────────────────────────────────────
provider "helm" {
  kubernetes {
    host                   = var.cluster_endpoint
    cluster_ca_certificate = base64decode(var.cluster_ca_certificate)
    token                  = data.aws_eks_cluster_auth.main.token
  }
}

provider "kubernetes" {
  host                   = var.cluster_endpoint
  cluster_ca_certificate = base64decode(var.cluster_ca_certificate)
  token                  = data.aws_eks_cluster_auth.main.token
}

# ─────────────────────────────────────────────
# Amazon Managed Service for Prometheus (AMP)
# Requirement 5.6
# ─────────────────────────────────────────────
resource "aws_prometheus_workspace" "main" {
  alias = "${var.project_name}-amp"

  tags = merge(local.common_tags, { Name = "${var.project_name}-amp" })
}

# ─────────────────────────────────────────────
# AWS Load Balancer Controller — Helm
# Requirement 5.4
# ─────────────────────────────────────────────
resource "kubernetes_service_account" "alb_controller" {
  metadata {
    name      = "aws-load-balancer-controller"
    namespace = "kube-system"
    annotations = {
      "eks.amazonaws.com/role-arn" = var.alb_controller_role_arn
    }
  }
}

resource "helm_release" "alb_controller" {
  name       = "aws-load-balancer-controller"
  repository = "https://aws.github.io/eks-charts"
  chart      = "aws-load-balancer-controller"
  namespace  = "kube-system"
  version    = "1.7.2"

  set {
    name  = "clusterName"
    value = var.cluster_name
  }

  set {
    name  = "serviceAccount.create"
    value = "false"
  }

  set {
    name  = "serviceAccount.name"
    value = kubernetes_service_account.alb_controller.metadata[0].name
  }

  set {
    name  = "region"
    value = var.aws_region
  }

  set {
    name  = "vpcId"
    value = var.vpc_id
  }

  depends_on = [kubernetes_service_account.alb_controller]
}

# ─────────────────────────────────────────────
# ADOT Collector — Kubernetes manifests
# Requirement 5.5
# ─────────────────────────────────────────────

resource "kubernetes_namespace" "tracing_demo" {
  metadata {
    name = "tracing-demo"
  }
}

# ServiceAccount with IRSA annotation
resource "kubernetes_service_account" "adot_collector" {
  metadata {
    name      = "adot-collector"
    namespace = "tracing-demo"
    annotations = {
      "eks.amazonaws.com/role-arn" = var.adot_collector_role_arn
    }
  }

  depends_on = [kubernetes_namespace.tracing_demo]
}

# ConfigMap — ADOT Collector pipeline config
resource "kubernetes_config_map" "adot_collector" {
  metadata {
    name      = "adot-collector-config"
    namespace = "tracing-demo"
  }

  data = {
    "adot-config.yaml" = <<-EOT
      extensions:
        sigv4auth:
          region: ${var.aws_region}
          service: aps

      receivers:
        otlp:
          protocols:
            grpc:
              endpoint: 0.0.0.0:4317
            http:
              endpoint: 0.0.0.0:4318

      processors:
        batch:
          timeout: 1s
          send_batch_size: 50

      exporters:
        awsxray:
          region: ${var.aws_region}
        prometheusremotewrite:
          endpoint: ${aws_prometheus_workspace.main.prometheus_endpoint}api/v1/remote_write
          auth:
            authenticator: sigv4auth

      service:
        extensions: [sigv4auth]
        pipelines:
          traces:
            receivers: [otlp]
            processors: [batch]
            exporters: [awsxray]
          metrics:
            receivers: [otlp]
            processors: [batch]
            exporters: [prometheusremotewrite]
    EOT
  }

  depends_on = [kubernetes_namespace.tracing_demo]
}

# Deployment
resource "kubernetes_deployment" "adot_collector" {
  metadata {
    name      = "adot-collector"
    namespace = "tracing-demo"
    labels = {
      app = "adot-collector"
    }
  }

  spec {
    replicas = 1

    selector {
      match_labels = {
        app = "adot-collector"
      }
    }

    template {
      metadata {
        labels = {
          app = "adot-collector"
        }
      }

      spec {
        service_account_name = kubernetes_service_account.adot_collector.metadata[0].name

        container {
          name  = "adot-collector"
          image = "public.ecr.aws/aws-observability/aws-otel-collector:latest"
          args  = ["--config=/conf/adot-config.yaml"]

          port {
            name           = "otlp-grpc"
            container_port = 4317
            protocol       = "TCP"
          }

          port {
            name           = "otlp-http"
            container_port = 4318
            protocol       = "TCP"
          }

          volume_mount {
            name       = "adot-config"
            mount_path = "/conf"
          }

          resources {
            requests = {
              cpu    = "100m"
              memory = "128Mi"
            }
            limits = {
              cpu    = "250m"
              memory = "256Mi"
            }
          }
        }

        volume {
          name = "adot-config"
          config_map {
            name = kubernetes_config_map.adot_collector.metadata[0].name
          }
        }
      }
    }
  }

  depends_on = [
    kubernetes_service_account.adot_collector,
    kubernetes_config_map.adot_collector,
  ]
}

# Service — expose OTLP ports within the cluster
resource "kubernetes_service" "adot_collector" {
  metadata {
    name      = "adot-collector"
    namespace = "tracing-demo"
  }

  spec {
    selector = {
      app = "adot-collector"
    }

    port {
      name        = "otlp-grpc"
      port        = 4317
      target_port = 4317
      protocol    = "TCP"
    }

    port {
      name        = "otlp-http"
      port        = 4318
      target_port = 4318
      protocol    = "TCP"
    }

    type = "ClusterIP"
  }
}
