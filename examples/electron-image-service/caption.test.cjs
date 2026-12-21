const test = require('node:test');
const assert = require('node:assert/strict');
const { join } = require('node:path');
const { createCaptioner } = require('./caption.cjs');
const { install } = require('./service.cjs');

const config = { enabled: true, nodePath: process.execPath, worker: join(__dirname, 'stub.cjs') };
const options = { device: 'cpu', signal: new AbortController().signal };
const preview = marker => ({ width: 1, height: 1, rgb: Buffer.from([marker, 0, 0]), private: () => {} });

test('requires opt-in, CPU and a bounded RGB preview', async () => {
  const describe = createCaptioner(config);
  await assert.rejects(createCaptioner({ ...config, enabled: undefined })(preview(0), options));
  await assert.rejects(describe(preview(0), { ...options, device: 'gpu' }));
  await assert.rejects(describe(preview(0), { ...options, signal: AbortSignal.abort() }));
  for (const bad of ['file', { ...preview(0), width: 2 }, { width: 1025, height: 1, rgb: new Uint8Array(3075) }]) {
    await assert.rejects(describe(bad, options));
  }
});

test('service forks a real child; abort, worker failures and disposal recover capacity', async () => {
  const handlers = new Map();
  const grant = install({ handle: (key, fn) => handlers.set(key, fn) }, createCaptioner(config));
  const senderFrame = { origin: 'app://editor', url: 'app://editor/index.html' };
  const sender = { mainFrame: senderFrame, isDestroyed: () => false };
  grant(sender, new Map([0, 1, 2, 3, 4].map(n => [String(n), preview(n)])));
  const call = (name, ...args) => handlers.get(`images:${name}`)({ sender, senderFrame }, ...args);
  const pending = call('describe', '1');
  call('cancel');
  assert.deepEqual(await pending, { status: 'cancelled' });
  for (const id of ['2', '3', '4']) assert.deepEqual(await call('describe', id), { status: 'unavailable' });
  assert.deepEqual(await call('describe', '0'), { status: 'ok', caption: 'synthetic' });
});

test('deadline kills a stuck child; failed startup rejects', async () => {
  const started = performance.now();
  await assert.rejects(createCaptioner({ ...config, timeoutMs: 500 })(preview(1), options), /unavailable/);
  assert.ok(performance.now() - started >= 450, 'child failed before the deadline');
  await assert.rejects(createCaptioner({ ...config, nodePath: join(__dirname, 'absent-node') })(preview(0), options), /unavailable/);
});
