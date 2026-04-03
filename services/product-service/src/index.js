'use strict';
require('./tracing');

const express = require('express');
const axios = require('axios');
const { trace, SpanStatusCode } = require('@opentelemetry/api');

const app = express();
const PORT = process.env.PORT || 3001;
const INVENTORY_SERVICE_URL = process.env.INVENTORY_SERVICE_URL || 'http://inventory-service:3002';

app.use(express.json());

// Log traceId middleware
app.use((req, res, next) => {
  const span = trace.getActiveSpan();
  const traceId = span?.spanContext().traceId || 'no-trace';
  console.log(`[product-service] traceId=${traceId} ${req.method} ${req.path}`);
  next();
});

app.get('/health', (req, res) => {
  res.json({ status: 'ok' });
});

app.get('/product', async (req, res) => {
  const span = trace.getActiveSpan();
  const traceId = span?.spanContext().traceId || 'no-trace';
  const { userId, amount } = req.query;

  let inventoryResult;
  try {
    // OTel auto-instrumentation propagates traceparent header automatically via axios
    const response = await axios.get(`${INVENTORY_SERVICE_URL}/inventory`, { params: { userId, amount } });
    inventoryResult = response.data;
  } catch (err) {
    span?.setStatus({ code: SpanStatusCode.ERROR, message: err.message });
    span?.recordException(err);
    console.error(`[product-service] inventory-service error: ${err.message}`);
    return res.status(502).json({ error: 'inventory-service unavailable' });
  }

  res.json({ name: 'Widget', price: 9.99, traceId, inventory: inventoryResult });
});

app.listen(PORT, () => {
  console.log(`[product-service] listening on port ${PORT}`);
});
