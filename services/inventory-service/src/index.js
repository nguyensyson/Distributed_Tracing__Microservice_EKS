'use strict';
require('./tracing');

const express = require('express');
const axios = require('axios');
const { trace, SpanStatusCode } = require('@opentelemetry/api');

const app = express();
const PORT = process.env.PORT || 3002;
const PAYMENT_SERVICE_URL = process.env.PAYMENT_SERVICE_URL || 'http://payment-service:3003';

app.use(express.json());

// Log traceId middleware
app.use((req, res, next) => {
  const span = trace.getActiveSpan();
  const traceId = span?.spanContext().traceId || 'no-trace';
  console.log(`[inventory-service] traceId=${traceId} ${req.method} ${req.path}`);
  next();
});

app.get('/health', (req, res) => {
  res.json({ status: 'ok' });
});

app.get('/inventory', async (req, res) => {
  const span = trace.getActiveSpan();
  const traceId = span?.spanContext().traceId || 'no-trace';
  const { userId, amount } = req.query;

  let paymentResult;
  try {
    // OTel auto-instrumentation propagates traceparent header automatically via axios
    const response = await axios.post(`${PAYMENT_SERVICE_URL}/payment`, { userId, amount: Number(amount) || 0 });
    paymentResult = response.data;
  } catch (err) {
    span?.setStatus({ code: SpanStatusCode.ERROR, message: err.message });
    span?.recordException(err);
    console.error(`[inventory-service] payment-service error: ${err.message}`);
    return res.status(502).json({ error: 'payment-service unavailable' });
  }

  res.json({ reserved: true, traceId, payment: paymentResult });
});

app.listen(PORT, () => {
  console.log(`[inventory-service] listening on port ${PORT}`);
});
