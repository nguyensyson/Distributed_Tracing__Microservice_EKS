# ── EKS ──────────────────────────────────────
output "cluster_name" {
  description = "Name of the EKS cluster"
  value       = module.eks.cluster_name
}

output "configure_kubectl" {
  description = "Run this command to configure kubectl for the cluster"
  value       = module.eks.configure_kubectl
}

output "cluster_endpoint" {
  description = "EKS cluster API server endpoint"
  value       = module.eks.cluster_endpoint
}

# ── AMP ──────────────────────────────────────
output "amp_workspace_url" {
  description = "Amazon Managed Prometheus workspace endpoint URL"
  value       = module.addons.amp_workspace_endpoint
}

output "amp_workspace_id" {
  description = "Amazon Managed Prometheus workspace ID"
  value       = module.addons.amp_workspace_id
}

# ── VPC ──────────────────────────────────────
output "vpc_id" {
  description = "ID of the VPC"
  value       = module.vpc.vpc_id
}

# ── IAM ──────────────────────────────────────
output "adot_collector_role_arn" {
  description = "IAM role ARN for the ADOT Collector (IRSA)"
  value       = module.iam_irsa.adot_collector_role_arn
}

output "alb_controller_role_arn" {
  description = "IAM role ARN for the ALB Controller (IRSA)"
  value       = module.iam_irsa.alb_controller_role_arn
}
