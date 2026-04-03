# Distributed Tracing on Amazon EKS

End-to-end distributed tracing demo using 5 Node.js microservices, OpenTelemetry, ADOT Collector, AWS X-Ray, and Amazon Managed Service for Prometheus — all running on EKS provisioned with Terraform.

---

## Architecture

```
                        Internet
                           │
                    ┌──────▼──────┐
                    │  AWS ALB    │  (ALB Ingress Controller)
                    └──────┬──────┘
                           │ HTTP POST /order
                    ┌──────▼──────────┐
                    │  order-service  │  :3000
                    └──────┬──────────┘
                           │ GET /product
              ┌────────────▼────────────┐
              │     product-service     │  :3001
              └────────────┬────────────┘
                           │ GET /inventory
              ┌────────────▼────────────┐
              │   inventory-service     │  :3002
              └────────────┬────────────┘
                           │ POST /payment
              ┌────────────▼────────────┐
              │    payment-service      │  :3003
              └────────────┬────────────┘
                           │ POST /notify
              ┌────────────▼────────────┐
              │  notification-service   │  :3004
              └─────────────────────────┘

  All services export OTLP (gRPC :4317) to ADOT Collector
                    ┌──────▼──────┐
                    │    ADOT     │
                    │  Collector  │
                    └──────┬──────┘
             ┌─────────────┴──────────────┐
      ┌───────▼──────┐     ┌──────────────▼──────────────┐
      │  AWS X-Ray   │     │  Amazon Managed Prometheus  │
      └──────────────┘     └─────────────────────────────┘

Namespace: tracing-demo
Infra:     Terraform (modules: vpc / eks / iam / addons)
```

---

## Prerequisites

| Tool | Minimum version | Install |
|------|----------------|---------|
| AWS CLI | v2.x | https://docs.aws.amazon.com/cli/latest/userguide/install-cliv2.html |
| Terraform | v1.5+ | https://developer.hashicorp.com/terraform/install |
| kubectl | v1.27+ | https://kubernetes.io/docs/tasks/tools/ |
| Docker | v24+ | https://docs.docker.com/get-docker/ |
| Node.js | v18+ | https://nodejs.org/ |
| curl | any | pre-installed on most systems |

---

## AWS Credentials & IAM Permissions

Configure your AWS credentials before running any commands:

```bash
aws configure
# or use environment variables:
export AWS_ACCESS_KEY_ID=<your-key-id>
export AWS_SECRET_ACCESS_KEY=<your-secret>
export AWS_DEFAULT_REGION=us-east-1
```

The IAM user/role running Terraform needs these permissions:

- `AmazonEKSFullAccess`
- `AmazonEC2FullAccess`
- `AmazonVPCFullAccess`
- `IAMFullAccess`
- `AWSXRayFullAccess`
- `AmazonPrometheusFullAccess`
- `ElasticLoadBalancingFullAccess`
- `AmazonECRFullAccess` (if pushing to ECR)

> For a tighter policy, scope each permission to the specific resources created by this project.

---

## Step-by-Step Setup

### 1. Build Docker images

```bash
# Build all 5 services
for svc in order-service product-service inventory-service payment-service notification-service; do
  docker build -t $svc:latest services/$svc
done
```

### 2. Push images to a registry

**Option A — Amazon ECR**

```bash
AWS_ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
AWS_REGION=us-east-1
ECR_REGISTRY="${AWS_ACCOUNT_ID}.dkr.ecr.${AWS_REGION}.amazonaws.com"

# Authenticate
aws ecr get-login-password --region $AWS_REGION \
  | docker login --username AWS --password-stdin $ECR_REGISTRY

# Create repos and push
for svc in order-service product-service inventory-service payment-service notification-service; do
  aws ecr create-repository --repository-name $svc --region $AWS_REGION 2>/dev/null || true
  docker tag $svc:latest $ECR_REGISTRY/$svc:latest
  docker push $ECR_REGISTRY/$svc:latest
done
```

**Option B — Docker Hub**

```bash
DOCKER_USER=<your-dockerhub-username>
docker login

for svc in order-service product-service inventory-service payment-service notification-service; do
  docker tag $svc:latest $DOCKER_USER/$svc:latest
  docker push $DOCKER_USER/$svc:latest
done
```

### 3. Provision infrastructure with Terraform

```bash
cd terraform

# Copy and edit variables
cp terraform.tfvars.example terraform.tfvars
# Edit terraform.tfvars: set aws_region, project_name, etc.

terraform init
terraform plan
terraform apply
```

Terraform will output:

```
cluster_name         = "tracing-demo-dev"
configure_kubectl    = "aws eks update-kubeconfig --region us-east-1 --name tracing-demo-dev"
amp_workspace_url    = "https://aps-workspaces.us-east-1.amazonaws.com/workspaces/ws-xxxx/"
```

### 4. Configure kubectl

```bash
# Use the configure_kubectl output from terraform apply:
aws eks update-kubeconfig --region us-east-1 --name tracing-demo-dev

# Verify
kubectl get nodes
```

### 5. Update image references in Kubernetes manifests

If using ECR, update the `image:` field in each deployment manifest:

```bash
ECR_REGISTRY="${AWS_ACCOUNT_ID}.dkr.ecr.${AWS_REGION}.amazonaws.com"

for svc in order-service product-service inventory-service payment-service notification-service; do
  sed -i "s|image: ${svc}:latest|image: ${ECR_REGISTRY}/${svc}:latest|g" k8s/${svc}/deployment.yaml
done
```

### 6. Deploy to Kubernetes

```bash
# Namespace first
kubectl apply -f k8s/namespace.yaml

# ADOT Collector
kubectl apply -f k8s/adot/

# All 5 services
for svc in order-service product-service inventory-service payment-service notification-service; do
  kubectl apply -f k8s/$svc/
done

# Ingress (ALB)
kubectl apply -f k8s/ingress.yaml
```

### 7. Verify the deployment

```bash
# Check all pods are Running
kubectl get pods -n tracing-demo

# Get the ALB DNS name (takes ~2 minutes to provision)
kubectl get ingress -n tracing-demo order-service-ingress \
  -o jsonpath='{.status.loadBalancer.ingress[0].hostname}'
```

Wait until the ALB shows an ADDRESS, then set:

```bash
export ALB_ENDPOINT="http://$(kubectl get ingress -n tracing-demo order-service-ingress \
  -o jsonpath='{.status.loadBalancer.ingress[0].hostname}')"
```

---

## Sample Requests & Expected Responses

### Health check

```bash
curl ${ALB_ENDPOINT}/health
```

```json
{ "status": "ok" }
```

### Create an order

```bash
curl -X POST ${ALB_ENDPOINT}/order \
  -H "Content-Type: application/json" \
  -d '{"productId":"p-001","quantity":2,"userId":"u-123"}'
```

Expected response:

```json
{
  "orderId": "ord-1712345678901",
  "status": "confirmed",
  "traceId": "4bf92f3577b34da6a3ce929d0e0e4736",
  "steps": {
    "product":      { "name": "Widget", "price": 9.99 },
    "inventory":    { "reserved": true },
    "payment":      { "charged": 19.98, "txId": "tx-1712345678902" },
    "notification": { "sent": true }
  }
}
```

The `traceId` in the response is the OpenTelemetry trace ID — use it to find the trace directly in X-Ray.

---

## Generating Rich Trace Data

Use the seed script to send 10 requests with varied payloads:

```bash
chmod +x scripts/seed.sh
./scripts/seed.sh ${ALB_ENDPOINT}
```

Output example:

```
==> Seeding trace data against: http://my-alb.us-east-1.elb.amazonaws.com/order
    Sending 10 POST /order requests...

  [1/10] productId=p-003 qty=2 userId=u-101 ... OK (HTTP 200) traceId=4bf92f3577b34da6a3ce929d0e0e4736
  [2/10] productId=p-001 qty=5 userId=u-104 ... OK (HTTP 200) traceId=7d3a1c9e2f4b5a6d8e9f0a1b2c3d4e5f
  ...
==> Done. 10/10 succeeded, 0 failed.
```

---

## Viewing Traces in AWS X-Ray

1. Open the [X-Ray console](https://console.aws.amazon.com/xray/home)
2. Select your region (e.g., `us-east-1`)
3. Go to **Traces** in the left sidebar
4. In the filter bar, enter: `service("order-service")`
5. You'll see a list of traces — click any one to open the trace map

**What you should see:**

- A service map showing all 5 nodes connected in sequence:
  `order-service → product-service → inventory-service → payment-service → notification-service`
- Each segment shows its individual latency
- The full trace timeline shows nested spans across all services
- Any errors appear highlighted in red with the error message

**Finding a specific trace by ID:**

```
# Use the traceId from the /order response (prepend "1-" + first 8 hex chars + "-" + remaining)
# X-Ray trace ID format: 1-<epoch-hex>-<trace-id-suffix>
# The OTel traceId maps to the X-Ray trace ID automatically via the ADOT awsxray exporter
```

Traces typically appear in X-Ray within **10–30 seconds** of the request.

---

## Verifying Metrics in Amazon Managed Prometheus

```bash
# Get the AMP workspace remote_write URL from terraform output
AMP_URL=$(cd terraform && terraform output -raw amp_workspace_url)

# Query using awscurl (install: pip install awscurl)
awscurl --service aps --region us-east-1 \
  "${AMP_URL}api/v1/query?query=http_server_duration_milliseconds_count" \
  | python3 -m json.tool
```

---

## Cleanup

```bash
# Remove K8s resources
kubectl delete namespace tracing-demo

# Destroy AWS infrastructure
cd terraform
terraform destroy
```

---

## Project Structure

```
.
├── services/
│   ├── order-service/          # POST /order — orchestrator
│   ├── product-service/        # GET  /product
│   ├── inventory-service/      # GET  /inventory
│   ├── payment-service/        # POST /payment
│   ├── notification-service/   # POST /notify
│   └── shared/                 # Shared tracing.js template
├── k8s/
│   ├── namespace.yaml
│   ├── ingress.yaml
│   ├── adot/                   # ADOT Collector manifests
│   └── <service>/              # deployment.yaml + service.yaml per service
├── terraform/
│   ├── main.tf
│   ├── variables.tf
│   ├── outputs.tf
│   └── modules/
│       ├── vpc/
│       ├── eks/
│       ├── iam/
│       └── addons/             # ALB Controller, ADOT, AMP
└── scripts/
    └── seed.sh                 # Generate 10 sample orders
```
