#!/usr/bin/env bash
# seed.sh — Send 10 POST /order requests to generate rich trace data in X-Ray
# Usage: ./scripts/seed.sh [ALB_ENDPOINT]
# Example: ./scripts/seed.sh http://my-alb-dns.us-east-1.elb.amazonaws.com

set -euo pipefail

ALB_ENDPOINT="${1:-http://localhost:3000}"
ORDER_URL="${ALB_ENDPOINT}/order"

PRODUCTS=("p-001" "p-002" "p-003" "p-004" "p-005")
USERS=("u-101" "u-102" "u-103" "u-104" "u-105")

echo "==> Seeding trace data against: ${ORDER_URL}"
echo "    Sending 10 POST /order requests..."
echo ""

SUCCESS=0
FAIL=0

for i in $(seq 1 10); do
  PRODUCT_ID="${PRODUCTS[$((RANDOM % ${#PRODUCTS[@]}))]}"
  USER_ID="${USERS[$((RANDOM % ${#USERS[@]}))]}"
  QUANTITY=$((RANDOM % 5 + 1))

  PAYLOAD=$(printf '{"productId":"%s","quantity":%d,"userId":"%s"}' "$PRODUCT_ID" "$QUANTITY" "$USER_ID")

  echo -n "  [${i}/10] productId=${PRODUCT_ID} qty=${QUANTITY} userId=${USER_ID} ... "

  HTTP_STATUS=$(curl -s -o /tmp/seed_response.json -w "%{http_code}" \
    -X POST "${ORDER_URL}" \
    -H "Content-Type: application/json" \
    -d "${PAYLOAD}" \
    --max-time 10)

  if [ "${HTTP_STATUS}" -eq 200 ]; then
    TRACE_ID=$(python3 -c "import json,sys; d=json.load(open('/tmp/seed_response.json')); print(d.get('traceId','n/a'))" 2>/dev/null \
      || grep -o '"traceId":"[^"]*"' /tmp/seed_response.json | cut -d'"' -f4 || echo "n/a")
    echo "OK (HTTP 200) traceId=${TRACE_ID}"
    SUCCESS=$((SUCCESS + 1))
  else
    echo "FAILED (HTTP ${HTTP_STATUS})"
    cat /tmp/seed_response.json 2>/dev/null || true
    FAIL=$((FAIL + 1))
  fi

  # Small delay between requests to spread spans across time
  sleep 1
done

echo ""
echo "==> Done. ${SUCCESS}/10 succeeded, ${FAIL} failed."
echo ""
echo "==> Next steps:"
echo "    1. Open AWS X-Ray console: https://console.aws.amazon.com/xray/home"
echo "    2. Go to 'Traces' and filter by Service: order-service"
echo "    3. You should see ${SUCCESS} new traces with the full 5-service call chain."
