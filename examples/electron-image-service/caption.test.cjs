const test = require('node:test');
const assert = require('node:assert/strict');
const { join } = require('node:path');
const { createCaptioner } = require('./caption.cjs');
const { fork } = require('node:child_process');
const { EventEmitter } = require('node:events');
const { startImages } = require('./host.cjs');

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

function host(settings) {
  const handlers = new Map();
  const authorize = startImages({ handle: (key, fn) => handlers.set(key, fn) }, {
    resourcesPath: join(__dirname, 'absent-resources'), optedIn: true, ...settings
  });
  return (assets = new Map(['0', '1', '2', '3', '4'].map(id => [id, id]))) => {
    const senderFrame = { origin: 'app://editor', url: 'app://editor/index.html' };
    const sender = Object.assign(new EventEmitter(), { mainFrame: senderFrame, isDestroyed: () => false });
    const cleanup = authorize({ webContents: sender }, assets);
    const call = (name, ...args) => handlers.get(`images:${name}`)({ sender, senderFrame }, ...args);
    return { cleanup, describe: id => call('describe', id), cancel: () => call('cancel') };
  };
}

test('disabled startup skips loading; absent optional pack returns unavailable without decoding', async () => {
  let loads = 0, decodes = 0;
  const makePreview = () => { decodes++; };
  for (const settings of [{ optedIn: false, load: () => { loads++; } }, {}]) {
    const editor = host({ makePreview, ...settings })();
    assert.deepEqual(await editor.describe('0'), { status: 'unavailable' });
    assert.deepEqual(await editor.describe('unknown'), { status: 'denied' });
    editor.cleanup();
  }
  assert.equal(loads, 0);
  assert.equal(decodes, 0);
});

test('real children acknowledge work; prompt abort frees one saturated slot before deadline', async () => {
  let ready, count = 0, decodes = 0;
  const bothStarted = new Promise(resolve => { ready = resolve; });
  const caption = createCaptioner({ ...config, timeoutMs: 15_000, spawnWorker(...args) {
    const child = fork(...args);
    child.once('message', value => {
      if (value === 'synthetic pending' && ++count === 2) ready('ready');
    });
    return child;
  } });
  const open = host({ load: () => ({ createCaptioner: () => caption }),
    makePreview: handle => { decodes++; return preview(Number(handle)); } });
  const a = open(), b = open(), c = open();
  assert.equal(decodes, 0);
  const started = performance.now();
  const first = a.describe('1'), second = b.describe('1');
  try {
    assert.equal(await Promise.race([bothStarted, first, second]), 'ready');
    assert.deepEqual(await c.describe('0'), { status: 'busy' });
    assert.equal(decodes, 2);
    a.cancel();
    assert.deepEqual(await first, { status: 'cancelled' });
    assert.deepEqual(await c.describe('0'), { status: 'ok', caption: 'synthetic' });
    assert.ok(performance.now() - started < 5000, 'abort and reuse must precede the 15s deadline');
  } finally {
    a.cleanup();
    b.cleanup();
    await Promise.all([first, second]);
  }
  for (const id of ['2', '3', '4']) assert.deepEqual(await c.describe(id), { status: 'unavailable' });
  c.cleanup();
});

test('deadline kills a stuck child; failed startup rejects', async () => {
  const started = performance.now();
  await assert.rejects(createCaptioner({ ...config, timeoutMs: 500 })(preview(1), options), /unavailable/);
  assert.ok(performance.now() - started >= 450, 'child failed before the deadline');
  await assert.rejects(createCaptioner({ ...config, nodePath: join(__dirname, 'absent-node') })(preview(0), options), /unavailable/);
});
