'use strict';

const http = require('node:http');

const PORT = Number(process.env.PORT || 3000);

function log(level, msg, fields = {}) {
  console.log(
    JSON.stringify({ ts: new Date().toISOString(), level, service: 'notify-svc', msg, ...fields })
  );
}

function send(res, status, body) {
  const payload = JSON.stringify(body);
  res.writeHead(status, {
    'Content-Type': 'application/json',
    'Content-Length': Buffer.byteLength(payload),
  });
  res.end(payload);
}

const server = http.createServer((req, res) => {
  let pathname;
  try {
    pathname = new URL(req.url, 'http://localhost').pathname;
  } catch {
    return send(res, 400, { error: 'bad request' });
  }

  // The requirement: log a message for every request.
  log('info', 'request received', { method: req.method, path: pathname });

  if (req.method !== 'GET') {
    return send(res, 405, { error: 'method not allowed' });
  }

  switch (pathname) {
    case '/health':
    case '/notify/health':
      return send(res, 200, { status: 'ok' });
    case '/notify':
      return send(res, 200, { service: 'notify-svc', message: 'notification service is running' });
    default:
      return send(res, 404, { error: 'not found' });
  }
});

// ALB idle timeout is 60s. If Node closes idle connections sooner, the ALB can
// reuse a connection Node just closed and return a 502. Stay above 60s.
server.keepAliveTimeout = 65_000;
server.headersTimeout = 66_000;

function shutdown(signal) {
  log('info', 'shutting down', { signal });
  server.close(() => process.exit(0));
  setTimeout(() => process.exit(1), 10_000).unref();
}

if (require.main === module) {
  process.on('SIGTERM', () => shutdown('SIGTERM'));
  process.on('SIGINT', () => shutdown('SIGINT'));
  server.listen(PORT, '0.0.0.0', () => log('info', 'listening', { port: PORT }));
}

module.exports = server;
