'use strict';
require('./tracing');

const express = require('express');
const { trace } = require('@opentelemetry/api');

const app = express();
const PORT = process.env.PORT || 3004;

app.use(express.json());

// Log traceId middleware
app.use((req, res, next) => {
  const span = trace.getActiveSpan();
  const traceId = span?.spanContext().traceId || 'no-trace';
  console.log(`[notification-service] traceId=${traceId} ${req.method} ${req.path}`);
  next();
});

app.get('/health', (req, res) => {
  res.json({ status: 'ok' });
});

app.post('/notify', (req, res) => {
  const span = trace.getActiveSpan();
  const traceId = span?.spanContext().traceId || 'no-trace';
  res.json({ sent: true, traceId });
});

app.listen(PORT, () => {
  console.log(`[notification-service] listening on port ${PORT}`);
});
