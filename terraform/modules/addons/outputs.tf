output "amp_workspace_id" {
  description = "ID of the Amazon Managed Prometheus workspace"
  value       = aws_prometheus_workspace.main.id
}

output "amp_workspace_arn" {
  description = "ARN of the Amazon Managed Prometheus workspace"
  value       = aws_prometheus_workspace.main.arn
}

output "amp_workspace_endpoint" {
  description = "Prometheus endpoint URL of the AMP workspace"
  value       = aws_prometheus_workspace.main.prometheus_endpoint
}

output "alb_controller_release_name" {
  description = "Helm release name of the AWS Load Balancer Controller"
  value       = helm_release.alb_controller.name
}

output "adot_collector_service_name" {
  description = "Kubernetes service name for the ADOT Collector"
  value       = kubernetes_service.adot_collector.metadata[0].name
}

output "adot_collector_namespace" {
  description = "Namespace where the ADOT Collector is deployed"
  value       = kubernetes_service.adot_collector.metadata[0].namespace
}
