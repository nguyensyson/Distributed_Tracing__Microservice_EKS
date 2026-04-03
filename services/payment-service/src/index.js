'use strict';
require('./tracing');

const express = require('express');
const axios = require('axios');
const { trace, SpanStatusCode } = require('@opentelemetry/api');

const app = express();
const PORT = process.env.PORT || 3003;
const NOTIFICATION_SERVICE_URL = process.env.NOTIFICATION_SERVICE_URL || 'http://notification-service:3004';

app.use(express.json());

// Log traceId middleware
app.use((req, res, next) => {
  const span = trace.getActiveSpan();
  const traceId = span?.spanContext().traceId || 'no-trace';
  console.log(`[payment-service] traceId=${traceId} ${req.method} ${req.path}`);
  next();
});

app.get('/health', (req, res) => {
  res.json({ status: 'ok' });
});

app.post('/payment', async (req, res) => {
  const span = trace.getActiveSpan();
  const traceId = span?.spanContext().traceId || 'no-trace';
  const { userId, amount } = req.body || {};

  try {
    // OTel auto-instrumentation propagates traceparent header automatically via axios
    await axios.post(`${NOTIFICATION_SERVICE_URL}/notify`, { userId, amount });
  } catch (err) {
    span?.setStatus({ code: SpanStatusCode.ERROR, message: err.message });
    span?.recordException(err);
    console.error(`[payment-service] notification-service error: ${err.message}`);
    return res.status(502).json({ error: 'notification-service unavailable' });
  }

  const txId = `tx-${Date.now()}`;
  res.json({ charged: amount || 0, txId, traceId });
});

app.listen(PORT, () => {
  console.log(`[payment-service] listening on port ${PORT}`);
});
