# Design Document — Distributed Tracing in Microservices on Amazon EKS

## Overview

Hệ thống demo gồm 5 Node.js microservices giao tiếp tuần tự qua HTTP, được deploy trên Amazon EKS. OpenTelemetry SDK được tích hợp vào từng service để tự động sinh trace/span và propagate trace context. ADOT Collector đóng vai trò trung gian, nhận telemetry từ các service và forward sang AWS X-Ray (traces) và Amazon Managed Service for Prometheus (metrics). Toàn bộ hạ tầng được provisioned bằng Terraform.

---

## Architecture

```
                        Internet
                           │
                    ┌──────▼──────┐
                    │  AWS ALB    │  (ALB Ingress Controller)
                    └──────┬──────┘
                           │ HTTP
                    ┌──────▼──────────┐
                    │  order-service  │
                    └──────┬──────────┘
                           │ HTTP + traceparent header
              ┌────────────▼────────────┐
              │     product-service     │
              └────────────┬────────────┘
                           │
              ┌────────────▼────────────┐
              │   inventory-service     │
              └────────────┬────────────┘
                           │
              ┌────────────▼────────────┐
              │    payment-service      │
              └────────────┬────────────┘
                           │
              ┌────────────▼────────────┐
              │  notification-service   │
              └─────────────────────────┘
                           │
              All services export OTLP
                           │
                    ┌──────▼──────┐
                    │    ADOT     │
                    │  Collector  │
                    └──────┬──────┘
                    ┌──────┴──────┐
                    │             │
             ┌──────▼──┐   ┌──────▼──────────────────┐
             │ X-Ray   │   │ Amazon Managed Prometheus│
             └─────────┘   └──────────────────────────┘
```

**Namespace:** `tracing-demo`  
**Registry:** Amazon ECR (hoặc Docker Hub)  
**Infra:** Terraform modules — vpc, eks, iam, addons

---

## Components and Interfaces

### 5 Node.js Services

Mỗi service có cấu trúc:
```
services/<name>/
  src/
    index.js        # Express app + OTel init
    tracing.js      # OpenTelemetry SDK setup
  package.json
  Dockerfile
```

| Service              | Port | Endpoint          | Gọi service tiếp theo  |
|----------------------|------|-------------------|------------------------|
| order-service        | 3000 | POST /order       | product-service        |
| product-service      | 3001 | GET  /product     | inventory-service      |
| inventory-service    | 3002 | GET  /inventory   | payment-service        |
| payment-service      | 3003 | POST /payment     | notification-service   |
| notification-service | 3004 | POST /notify      | —                      |

**Inter-service URLs (trong K8s):**
- `http://product-service.tracing-demo.svc.cluster.local:3001`
- `http://inventory-service.tracing-demo.svc.cluster.local:3002`
- `http://payment-service.tracing-demo.svc.cluster.local:3003`
- `http://notification-service.tracing-demo.svc.cluster.local:3004`

Các URL này được truyền qua environment variables để dễ override khi chạy local.

### ADOT Collector

Deploy dưới dạng **Deployment** (1 replica) trong namespace `tracing-demo`.

```yaml
# ADOT Collector config (adot-config.yaml)
receivers:
  otlp:
    protocols:
      grpc:  # port 4317
      http:  # port 4318

processors:
  batch: {}

exporters:
  awsxray:
    region: <AWS_REGION>
  prometheusremotewrite:
    endpoint: <AMP_REMOTE_WRITE_URL>
    auth:
      authenticator: sigv4auth

extensions:
  sigv4auth:
    region: <AWS_REGION>
    service: aps

service:
  pipelines:
    traces:
      receivers: [otlp]
      processors: [batch]
      exporters: [awsxray]
    metrics:
      receivers: [otlp]
      processors: [batch]
      exporters: [prometheusremotewrite]
```

---

## Data Models

### Request/Response (đơn giản cho demo)

**POST /order**
```json
// Request
{ "productId": "p-001", "quantity": 2, "userId": "u-123" }

// Response
{
  "orderId": "ord-<uuid>",
  "status": "confirmed",
  "traceId": "<otel-trace-id>",
  "steps": {
    "product": { "name": "Widget", "price": 9.99 },
    "inventory": { "reserved": true },
    "payment": { "charged": 19.98, "txId": "tx-<uuid>" },
    "notification": { "sent": true }
  }
}
```

Mỗi service trả về một object đơn giản. order-service tổng hợp kết quả từ tất cả downstream services và trả về response cuối cùng kèm `traceId` để dễ demo.

---

## Distributed Tracing — Cơ chế hoạt động

### Trace Propagation Flow

```
Client
  │  POST /order
  ▼
order-service
  ├─ OTel auto-instrument tạo ROOT SPAN (trace_id = abc123)
  ├─ axios call → product-service
  │    Header: traceparent: 00-abc123-spanA-01
  │    product-service tạo CHILD SPAN (parent = spanA)
  │    axios call → inventory-service
  │         Header: traceparent: 00-abc123-spanB-01
  │         inventory-service tạo CHILD SPAN (parent = spanB)
  │         axios call → payment-service
  │              Header: traceparent: 00-abc123-spanC-01
  │              payment-service tạo CHILD SPAN (parent = spanC)
  │              axios call → notification-service
  │                   Header: traceparent: 00-abc123-spanD-01
  │                   notification-service tạo CHILD SPAN (parent = spanD)
  │
  └─ Tất cả spans export sang ADOT Collector qua OTLP
```

### OpenTelemetry SDK Setup (tracing.js)

```javascript
// Chạy TRƯỚC khi require bất kỳ module nào khác
const { NodeSDK } = require('@opentelemetry/sdk-node');
const { OTLPTraceExporter } = require('@opentelemetry/exporter-trace-otlp-grpc');
const { getNodeAutoInstrumentations } = require('@opentelemetry/auto-instrumentations-node');
const { Resource } = require('@opentelemetry/resources');
const { SemanticResourceAttributes } = require('@opentelemetry/semantic-conventions');

const sdk = new NodeSDK({
  resource: new Resource({
    [SemanticResourceAttributes.SERVICE_NAME]: process.env.SERVICE_NAME,
  }),
  traceExporter: new OTLPTraceExporter({
    url: process.env.OTEL_EXPORTER_OTLP_ENDPOINT || 'http://adot-collector:4317',
  }),
  instrumentations: [getNodeAutoInstrumentations()],
});

sdk.start();
```

`tracing.js` được require đầu tiên trong `index.js` để đảm bảo auto-instrumentation hoạt động trước khi Express khởi động.

### Trace ID trong logs

```javascript
const { trace } = require('@opentelemetry/api');

app.use((req, res, next) => {
  const span = trace.getActiveSpan();
  const traceId = span?.spanContext().traceId || 'no-trace';
  console.log(`[${process.env.SERVICE_NAME}] traceId=${traceId} ${req.method} ${req.path}`);
  next();
});
```

---

## Kubernetes Structure

```
k8s/
  namespace.yaml
  order-service/
    deployment.yaml
    service.yaml
  product-service/
    deployment.yaml
    service.yaml
  inventory-service/
    deployment.yaml
    service.yaml
  payment-service/
    deployment.yaml
    service.yaml
  notification-service/
    deployment.yaml
    service.yaml
  adot/
    configmap.yaml
    deployment.yaml
    service.yaml
  ingress.yaml
```

**Resource limits (mỗi service):**
```yaml
resources:
  requests:
    cpu: "100m"
    memory: "128Mi"
  limits:
    cpu: "250m"
    memory: "256Mi"
```

---

## Terraform Structure

```
terraform/
  main.tf           # root module, gọi các sub-modules
  variables.tf
  outputs.tf
  terraform.tfvars.example
  modules/
    vpc/            # VPC, subnets, IGW, NAT
    eks/            # EKS cluster + node group
    iam/            # IAM roles: EKS, ADOT, ALB, AMP
    addons/         # Helm: ALB Controller, ADOT, AMP workspace
```

**Key outputs:**
- `cluster_name`
- `configure_kubectl` — lệnh aws eks update-kubeconfig
- `amp_workspace_url`
- `alb_dns` (sau khi deploy ingress)

**IAM Roles cần thiết:**
- `eks-cluster-role` — AmazonEKSClusterPolicy
- `eks-node-role` — AmazonEKSWorkerNodePolicy, AmazonEC2ContainerRegistryReadOnly, AmazonEKS_CNI_Policy
- `adot-collector-role` — AWSXRayDaemonWriteAccess, AmazonPrometheusRemoteWriteAccess (IRSA)
- `alb-controller-role` — custom policy cho ALB Controller (IRSA)

---

## Error Handling

- Mỗi service wrap downstream HTTP call trong try/catch, trả về HTTP 502 nếu downstream fail.
- Span status được set thành ERROR khi có exception, giúp X-Ray hiển thị lỗi rõ ràng.
- ADOT Collector dùng `batch` processor với retry để tránh mất trace khi X-Ray tạm thời không khả dụng.

```javascript
try {
  const result = await axios.get(PRODUCT_SERVICE_URL + '/product');
  // ...
} catch (err) {
  const span = trace.getActiveSpan();
  span?.setStatus({ code: SpanStatusCode.ERROR, message: err.message });
  span?.recordException(err);
  return res.status(502).json({ error: 'product-service unavailable' });
}
```

---

## Testing Strategy

Vì đây là demo, testing tập trung vào integration smoke tests:

1. **Local smoke test** — chạy tất cả services với `docker-compose` (optional), gọi `POST /order`, verify response có `traceId`.
2. **K8s health check** — mỗi Deployment có `livenessProbe` và `readinessProbe` trên `/health` endpoint.
3. **Trace verification** — sau khi deploy, chạy `curl` script và kiểm tra trace xuất hiện trong X-Ray console trong vòng 30 giây.
4. **Metrics verification** — kiểm tra AMP có nhận metrics bằng `awscurl` query.
