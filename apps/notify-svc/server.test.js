'use strict';

const { test, before, after } = require('node:test');
const assert = require('node:assert/strict');
const server = require('./server');

let base;

before(async () => {
  await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
  base = `http://127.0.0.1:${server.address().port}`;
});

after(async () => {
  server.closeAllConnections();
  await new Promise((resolve) => server.close(resolve));
});

test('GET /health returns ok', async () => {
  const res = await fetch(`${base}/health`);
  assert.equal(res.status, 200);
  assert.deepEqual(await res.json(), { status: 'ok' });
});

test('GET /notify/health returns ok (path-routed by the ALB)', async () => {
  const res = await fetch(`${base}/notify/health`);
  assert.equal(res.status, 200);
});

test('GET /notify returns service info', async () => {
  const res = await fetch(`${base}/notify`);
  assert.equal(res.status, 200);
  assert.equal((await res.json()).service, 'notify-svc');
});

test('unknown path returns 404', async () => {
  assert.equal((await fetch(`${base}/nope`)).status, 404);
});

test('POST returns 405', async () => {
  assert.equal((await fetch(`${base}/health`, { method: 'POST' })).status, 405);
});
