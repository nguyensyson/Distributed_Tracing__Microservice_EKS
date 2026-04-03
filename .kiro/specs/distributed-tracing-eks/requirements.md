# Requirements Document

## Introduction

Dự án này xây dựng một hệ thống microservices demo hoàn chỉnh để minh họa Distributed Tracing end-to-end trên Amazon EKS. Hệ thống gồm 5 Node.js services giao tiếp tuần tự với nhau, tích hợp OpenTelemetry SDK, và sử dụng AWS Distro for OpenTelemetry (ADOT) để thu thập và gửi trace lên AWS X-Ray, metrics lên Amazon Managed Service for Prometheus. Toàn bộ hạ tầng được provisioned bằng Terraform.

## Requirements

### Requirement 1 — Backend Microservices (Node.js)

**User Story:** As a demo presenter, I want 5 Node.js microservices with REST endpoints, so that I can demonstrate a realistic distributed system call chain.

#### Acceptance Criteria

1. WHEN the project is set up THEN the system SHALL contain 5 separate Node.js (Express) services: order-service, product-service, inventory-service, payment-service, notification-service.
2. WHEN a request hits order-service THEN it SHALL call product-service → inventory-service → payment-service → notification-service sequentially via HTTP.
3. WHEN each service receives a request THEN it SHALL expose at least one REST endpoint (e.g., GET/POST /order, /product, /inventory, /payment, /notification).
4. WHEN HTTP calls are made between services THEN the system SHALL use axios or native fetch for inter-service communication.
5. WHEN a request is processed THEN each service SHALL log the trace_id to stdout.

### Requirement 2 — OpenTelemetry Integration

**User Story:** As a demo presenter, I want OpenTelemetry SDK integrated in every service, so that traces and spans are automatically generated and propagated across all services.

#### Acceptance Criteria

1. WHEN a service starts THEN it SHALL initialize the OpenTelemetry SDK with OTLP exporter pointing to the ADOT Collector.
2. WHEN order-service makes an outbound HTTP call THEN it SHALL propagate the trace context (traceparent header) to downstream services.
3. WHEN a downstream service receives a request THEN it SHALL extract the trace context and create a child span under the same trace.
4. WHEN any service handles a request THEN it SHALL automatically generate spans via auto-instrumentation (http, express).
5. WHEN a span is created THEN the service SHALL include service.name as a resource attribute.

### Requirement 3 — Docker

**User Story:** As a developer, I want each service containerized with an optimized Dockerfile, so that images can be built and pushed to a container registry.

#### Acceptance Criteria

1. WHEN building a service THEN each service SHALL have its own Dockerfile using node:alpine as base image.
2. WHEN the Dockerfile is built THEN it SHALL produce a minimal image with only production dependencies.
3. WHEN pushing images THEN the README SHALL document steps for both Docker Hub and Amazon ECR.
4. WHEN the container starts THEN it SHALL expose the correct port and run the Node.js application.

### Requirement 4 — Kubernetes Manifests (EKS)

**User Story:** As a DevOps engineer, I want Kubernetes manifests for all services, so that I can deploy the demo to an EKS cluster.

#### Acceptance Criteria

1. WHEN deploying THEN each service SHALL have a Deployment and a Service manifest.
2. WHEN deploying THEN all resources SHALL be placed in a dedicated namespace (tracing-demo).
3. WHEN a Deployment is created THEN it SHALL include basic CPU and memory resource limits/requests.
4. WHEN external access is needed THEN an Ingress resource using AWS ALB Ingress Controller SHALL route public traffic to order-service.
5. WHEN the ALB Ingress is configured THEN it SHALL use the correct annotations for the AWS Load Balancer Controller.

### Requirement 5 — Terraform Infrastructure

**User Story:** As a DevOps engineer, I want Terraform code to provision all required AWS infrastructure, so that the environment can be created and destroyed repeatably.

#### Acceptance Criteria

1. WHEN running Terraform THEN it SHALL create a VPC with public and private subnets across multiple AZs.
2. WHEN running Terraform THEN it SHALL create an EKS cluster with a managed node group.
3. WHEN running Terraform THEN it SHALL create all necessary IAM roles and policies (EKS, ADOT, X-Ray, Prometheus, ALB Controller).
4. WHEN the EKS cluster is ready THEN Terraform SHALL install the AWS Load Balancer Controller add-on.
5. WHEN the EKS cluster is ready THEN Terraform SHALL install the ADOT Collector as a DaemonSet or Deployment via Helm/manifest.
6. WHEN the EKS cluster is ready THEN Terraform SHALL set up Amazon Managed Service for Prometheus (AMP) workspace.
7. WHEN Terraform apply completes THEN it SHALL output: cluster name, kubeconfig command, ALB DNS name, AMP workspace URL.
8. WHEN organizing Terraform code THEN it SHALL use a clear module structure (vpc, eks, iam, addons).

### Requirement 6 — Distributed Tracing Setup (ADOT Collector)

**User Story:** As a demo presenter, I want the ADOT Collector configured to receive traces from services and forward them to X-Ray and Prometheus, so that I can visualize the full call chain.

#### Acceptance Criteria

1. WHEN services export telemetry THEN the ADOT Collector SHALL receive traces via OTLP (gRPC or HTTP).
2. WHEN the ADOT Collector receives traces THEN it SHALL forward them to AWS X-Ray.
3. WHEN the ADOT Collector receives metrics THEN it SHALL forward them to Amazon Managed Service for Prometheus via remote_write.
4. WHEN a trace is viewed in X-Ray THEN it SHALL show the full call chain: order → product → inventory → payment → notification.
5. WHEN a trace is viewed in X-Ray THEN it SHALL show per-service latency for each segment.
6. WHEN the ADOT Collector is deployed THEN it SHALL run as a sidecar or centralized Deployment in the tracing-demo namespace.

### Requirement 7 — Demo Scenarios

**User Story:** As a demo presenter, I want clear demo scenarios with sample requests, so that I can walk through the tracing flow during a presentation.

#### Acceptance Criteria

1. WHEN running the demo THEN there SHALL be a sample curl/Postman request to create an order via the ALB endpoint.
2. WHEN the request completes THEN the presenter SHALL be able to find the trace in AWS X-Ray console within 30 seconds.
3. WHEN viewing the trace in X-Ray THEN it SHALL display all 5 service segments with their latencies.
4. WHEN running the demo THEN there SHALL be a script or instructions to generate multiple requests for richer trace data.

### Requirement 8 — README Documentation

**User Story:** As a developer or presenter, I want a comprehensive README, so that anyone can set up and run the demo from scratch.

#### Acceptance Criteria

1. WHEN reading the README THEN it SHALL list all prerequisites (AWS CLI, Terraform, kubectl, Docker, Node.js versions).
2. WHEN following the README THEN it SHALL provide step-by-step instructions: build images → push to registry → terraform apply → configure kubeconfig → deploy k8s manifests → verify ALB.
3. WHEN running the demo THEN the README SHALL include sample curl commands and expected responses.
4. WHEN verifying tracing THEN the README SHALL explain how to open X-Ray, find the trace, and interpret the service map.
5. WHEN reading the README THEN it SHALL include an architecture diagram (ASCII or Mermaid).
6. WHEN setting up AWS credentials THEN the README SHALL explain the required IAM permissions.
