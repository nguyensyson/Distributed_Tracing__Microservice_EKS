# Implementation Plan

- [x] 1. Scaffold project structure and shared tracing module





  - Tạo thư mục `services/` với 5 sub-folders
  - Viết `tracing.js` dùng chung làm template cho tất cả services (OTel SDK init, OTLP exporter, auto-instrumentation)
  - Tạo `package.json` template với các dependencies: express, axios, @opentelemetry/sdk-node, @opentelemetry/auto-instrumentations-node, @opentelemetry/exporter-trace-otlp-grpc
  - _Requirements: 1.1, 2.1, 2.5_

- [x] 2. Implement notification-service




  - [x] 2.1 Viết `src/tracing.js` — khởi tạo OTel SDK với SERVICE_NAME=notification-service


    - Require tracing.js đầu tiên trong index.js
    - _Requirements: 2.1, 2.5_
  - [x] 2.2 Viết `src/index.js` — Express app với endpoint `POST /notify` và `GET /health`


    - Log traceId ra stdout trong middleware
    - Trả về `{ sent: true, traceId }`
    - _Requirements: 1.3, 1.5, 2.4_
  - [x] 2.3 Viết `Dockerfile` dùng node:alpine, chỉ copy production files


    - _Requirements: 3.1, 3.2_

- [x] 3. Implement payment-service





  - [x] 3.1 Viết `src/tracing.js` với SERVICE_NAME=payment-service


    - _Requirements: 2.1, 2.5_
  - [x] 3.2 Viết `src/index.js` — endpoint `POST /payment`, gọi notification-service qua axios


    - Propagate trace context tự động qua axios (OTel auto-instrument)
    - Error handling: catch axios error, set span status ERROR, trả về 502
    - _Requirements: 1.2, 1.4, 2.2, 2.3, 4.1_
  - [x] 3.3 Viết `Dockerfile`


    - _Requirements: 3.1, 3.2_



- [x] 4. Implement inventory-service



  - [x] 4.1 Viết `src/tracing.js` với SERVICE_NAME=inventory-service


    - _Requirements: 2.1, 2.5_
  - [x] 4.2 Viết `src/index.js` — endpoint `GET /inventory`, gọi payment-service qua axios


    - Log traceId, error handling với span status ERROR
    - _Requirements: 1.2, 1.3, 1.4, 1.5, 2.2, 2.3_
  - [x] 4.3 Viết `Dockerfile`


    - _Requirements: 3.1, 3.2_


- [x] 5. Implement product-service





  - [x] 5.1 Viết `src/tracing.js` với SERVICE_NAME=product-service

    - _Requirements: 2.1, 2.5_
  - [x] 5.2 Viết `src/index.js` — endpoint `GET /product`, gọi inventory-service qua axios


    - Log traceId, error handling với span status ERROR
    - _Requirements: 1.2, 1.3, 1.4, 1.5, 2.2, 2.3_

  - [x] 5.3 Viết `Dockerfile`

    - _Requirements: 3.1, 3.2_

- [x] 6. Implement order-service (orchestrator)





  - [x] 6.1 Viết `src/tracing.js` với SERVICE_NAME=order-service


    - _Requirements: 2.1, 2.5_
  - [x] 6.2 Viết `src/index.js` — endpoint `POST /order` gọi tuần tự product → inventory → payment → notification


    - Tổng hợp kết quả từ tất cả services
    - Trả về response kèm `traceId` lấy từ active span context
    - Log traceId, error handling đầy đủ
    - _Requirements: 1.2, 1.3, 1.4, 1.5, 2.2, 2.3, 7.1_
  - [x] 6.3 Viết `Dockerfile`


    - _Requirements: 3.1, 3.2_
-

- [x] 7. Create Kubernetes manifests




  - [x] 7.1 Viết `k8s/namespace.yaml` tạo namespace `tracing-demo`


    - _Requirements: 4.2_
  - [x] 7.2 Viết Deployment + Service manifest cho từng service (5 services)


    - Mỗi Deployment set env vars: SERVICE_NAME, OTEL_EXPORTER_OTLP_ENDPOINT, URL của downstream service
    - Thêm resource limits/requests (cpu: 100m/250m, memory: 128Mi/256Mi)
    - Thêm livenessProbe và readinessProbe trên `/health`
    - _Requirements: 4.1, 4.3_
  - [x] 7.3 Viết `k8s/adot/configmap.yaml` — ADOT Collector config (OTLP receiver, X-Ray exporter, AMP remote_write)


    - _Requirements: 6.1, 6.2, 6.3_
  - [x] 7.4 Viết `k8s/adot/deployment.yaml` và `k8s/adot/service.yaml` cho ADOT Collector


    - Mount configmap, expose port 4317 (gRPC) và 4318 (HTTP)
    - _Requirements: 6.6_
  - [x] 7.5 Viết `k8s/ingress.yaml` — ALB Ingress route traffic vào order-service


    - Thêm annotations cho AWS Load Balancer Controller (internet-facing, target-type: ip)
    - _Requirements: 4.4, 4.5_

- [x] 8. Write Terraform — vpc module



  - Viết `terraform/modules/vpc/main.tf` — VPC, public/private subnets (2 AZs), IGW, NAT Gateway, route tables
  - Viết `terraform/modules/vpc/variables.tf` và `outputs.tf`
  - _Requirements: 5.1_

- [x] 9. Write Terraform — iam module





  - Viết `terraform/modules/iam/main.tf` — IAM roles: eks-cluster-role, eks-node-role, adot-irsa-role, alb-controller-irsa-role
  - Attach các managed policies phù hợp (AWSXRayDaemonWriteAccess, AmazonPrometheusRemoteWriteAccess, v.v.)
  - Viết `terraform/modules/iam/variables.tf` và `outputs.tf`
  - _Requirements: 5.3_

- [x] 10. Write Terraform — eks module





  - Viết `terraform/modules/eks/main.tf` — EKS cluster + managed node group (t3.medium, min 2 / max 4 nodes)
  - Viết `terraform/modules/eks/variables.tf` và `outputs.tf`
  - _Requirements: 5.2_

- [x] 11. Write Terraform — addons module





  - Viết `terraform/modules/addons/main.tf`:
    - Tạo AMP workspace
    - Cài AWS Load Balancer Controller qua Helm
    - Deploy ADOT Collector qua kubectl manifest hoặc Helm
  - Viết `terraform/modules/addons/variables.tf` và `outputs.tf`
  - _Requirements: 5.4, 5.5, 5.6_

- [x] 12. Write Terraform root module




  - Viết `terraform/main.tf` — gọi các modules vpc, iam, eks, addons theo đúng thứ tự dependency
  - Viết `terraform/variables.tf`, `terraform/outputs.tf` (cluster_name, configure_kubectl, amp_workspace_url)
  - Viết `terraform/terraform.tfvars.example`
  - _Requirements: 5.7, 5.8_


- [x] 13. Write demo scripts and README




  - [x] 13.1 Viết `scripts/seed.sh` — script gửi 10 POST /order requests để tạo trace data phong phú


    - _Requirements: 7.4_
  - [x] 13.2 Viết `README.md` hoàn chỉnh:


    - Prerequisites, AWS credentials setup
    - Step-by-step: build images → push ECR/DockerHub → terraform apply → kubeconfig → kubectl apply → verify
    - Sample curl commands với expected response
    - Hướng dẫn xem trace trong X-Ray console
    - Architecture diagram (ASCII)
    - _Requirements: 8.1, 8.2, 8.3, 8.4, 8.5, 8.6_
