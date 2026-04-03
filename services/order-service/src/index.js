'use strict';
require('./tracing');

const express = require('express');
const axios = require('axios');
const { trace, SpanStatusCode } = require('@opentelemetry/api');

const app = express();
const PORT = process.env.PORT || 3000;
const PRODUCT_SERVICE_URL = process.env.PRODUCT_SERVICE_URL || 'http://product-service:3001';

app.use(express.json());

// Log traceId middleware
app.use((req, res, next) => {
  const span = trace.getActiveSpan();
  const traceId = span?.spanContext().traceId || 'no-trace';
  console.log(`[order-service] traceId=${traceId} ${req.method} ${req.path}`);
  next();
});

app.get('/health', (req, res) => {
  res.json({ status: 'ok' });
});

app.post('/order', async (req, res) => {
  const span = trace.getActiveSpan();
  const traceId = span?.spanContext().traceId || 'no-trace';
  const { productId, quantity, userId } = req.body || {};

  // Call product-service, which chains: product → inventory → payment → notification
  let productResult;
  try {
    const response = await axios.get(`${PRODUCT_SERVICE_URL}/product`, {
      params: { userId, amount: (quantity || 1) * 9.99 },
    });
    productResult = response.data;
  } catch (err) {
    span?.setStatus({ code: SpanStatusCode.ERROR, message: err.message });
    span?.recordException(err);
    console.error(`[order-service] product-service error: ${err.message}`);
    return res.status(502).json({ error: 'product-service unavailable' });
  }

  // Unpack nested results from the chain
  const inventoryResult = productResult.inventory || {};
  const paymentResult = inventoryResult.payment || {};
  const notificationResult = paymentResult.notification || {};

  const orderId = `ord-${Date.now()}`;

  res.json({
    orderId,
    status: 'confirmed',
    traceId,
    steps: {
      product: { name: productResult.name, price: productResult.price },
      inventory: { reserved: inventoryResult.reserved },
      payment: { charged: paymentResult.charged, txId: paymentResult.txId },
      notification: { sent: notificationResult.sent ?? true },
    },
  });
});

app.listen(PORT, () => {
  console.log(`[order-service] listening on port ${PORT}`);
});
