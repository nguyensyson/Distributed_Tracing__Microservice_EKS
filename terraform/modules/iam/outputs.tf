output "eks_cluster_role_arn" {
  description = "ARN of the EKS cluster IAM role"
  value       = aws_iam_role.eks_cluster.arn
}

output "eks_cluster_role_name" {
  description = "Name of the EKS cluster IAM role"
  value       = aws_iam_role.eks_cluster.name
}

output "eks_node_role_arn" {
  description = "ARN of the EKS node IAM role"
  value       = aws_iam_role.eks_node.arn
}

output "eks_node_role_name" {
  description = "Name of the EKS node IAM role"
  value       = aws_iam_role.eks_node.name
}

output "adot_collector_role_arn" {
  description = "ARN of the ADOT Collector IRSA role"
  value       = aws_iam_role.adot_collector.arn
}

output "alb_controller_role_arn" {
  description = "ARN of the ALB Controller IRSA role"
  value       = aws_iam_role.alb_controller.arn
}
