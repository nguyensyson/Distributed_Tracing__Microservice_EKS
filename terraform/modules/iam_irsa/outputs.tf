output "adot_collector_role_arn" {
  description = "ARN of the ADOT Collector IRSA role"
  value       = aws_iam_role.adot_collector.arn
}

output "alb_controller_role_arn" {
  description = "ARN of the ALB Controller IRSA role"
  value       = aws_iam_role.alb_controller.arn
}
