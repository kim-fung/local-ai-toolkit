const test = require('node:test');
const assert = require('node:assert/strict');
const { install } = require('./service.cjs');
const { EventEmitter } = require('node:events');
const { createAuthorizer } = require('./host.cjs');

const frame = () => ({ origin: 'app://editor', url: 'app://editor/index.html' });
const windowSender = () => ({ mainFrame: frame(), isDestroyed: () => false });

// Synthetic fake backend: no files, images or inference. Ignores abort on purpose.
function fixture() {
  const handlers = new Map();
  const jobs = [];
  const grant = install({ handle: (name, fn) => handlers.set(name, fn) },
    (asset, options) => new Promise((resolve, reject) => {
      jobs.push({ asset, ...options, resolve, reject });
    }));
  const a = windowSender(), b = windowSender();
  const assets = new Map([['img1', 'fixture-a'], ['img2', 'fixture-b']]);
  const revoke = grant(a, assets);
  grant(b, new Map([['img3', 'fixture-c']]));
  function call(sender, method, ...args) {
    return handlers.get(`images:${method}`)({ sender, senderFrame: sender.mainFrame }, ...args);
  }
  return { a, b, handlers, jobs, revoke, assets, call };
}

test('registers only describe and cancel', () => {
  const channels = [];
  install({ handle: name => channels.push(name) }, async () => 'synthetic');
  assert.deepEqual(channels.sort(), ['images:cancel', 'images:describe']);
});

test('only the granted main frame can resolve its own image IDs', async () => {
  const { a, b, handlers, jobs, assets, call } = fixture();
  assets.set('img4', 'not granted');
  for (const id of ['img4', 'img3', '../img1', 'https://example.invalid', {}, null]) {
    assert.deepEqual(await call(a, 'describe', id), { status: 'denied' });
  }
  assert.deepEqual(await call(a, 'describe', 'img1', 'gpu'), { status: 'denied' });
  assert.deepEqual(await call(windowSender(), 'describe', 'img1'), { status: 'denied' });
  for (const senderFrame of [null, frame(), b.mainFrame]) {
    assert.deepEqual(await handlers.get('images:describe')({ sender: a, senderFrame }, 'img1'),
      { status: 'denied' });
  }
  a.mainFrame.origin = 'null';
  assert.deepEqual(await call(a, 'describe', 'img1'), { status: 'denied' });
  assert.equal(jobs.length, 0);
});

test('new selection supersedes old work even if the backend ignores abort', async () => {
  const { a, call, jobs } = fixture();
  const old = call(a, 'describe', 'img1');
  const current = call(a, 'describe', 'img2');
  assert.equal(jobs[0].signal.aborted, true);
  assert.equal(jobs[1].asset, 'fixture-b');
  assert.equal(jobs[1].device, 'cpu');
  jobs[1].resolve('Synthetic B');
  assert.deepEqual(await current, { status: 'ok', caption: 'Synthetic B' });
  jobs[0].resolve('Synthetic A');
  assert.deepEqual(await old, { status: 'cancelled' });
});

test('cancel is window scoped and draining jobs still occupy both slots', async () => {
  const { a, b, call, jobs } = fixture();
  const first = call(a, 'describe', 'img1');
  const second = call(b, 'describe', 'img3');
  assert.deepEqual(await call(b, 'cancel', 'img1'), { status: 'denied' });
  assert.equal(jobs[1].signal.aborted, false);
  assert.deepEqual(await call(b, 'cancel'), { status: 'cancelled' });
  assert.equal(jobs[0].signal.aborted, false);
  assert.equal(jobs[1].signal.aborted, true);
  assert.deepEqual(await call(a, 'describe', 'img2'), { status: 'busy' });
  assert.equal(jobs[0].signal.aborted, true);
  assert.equal(jobs.length, 2);
  jobs[0].resolve('late');
  jobs[1].reject(new Error('aborted'));
  assert.deepEqual(await Promise.all([first, second]), [{ status: 'cancelled' }, { status: 'cancelled' }]);
});

test('revocation and frame replacement prevent late delivery', async () => {
  const { a, b, call, jobs, revoke } = fixture();
  const first = call(a, 'describe', 'img1');
  const second = call(b, 'describe', 'img3');
  revoke();
  assert.equal(jobs[0].signal.aborted, true);
  assert.deepEqual(await call(a, 'describe', 'img1'), { status: 'denied' });
  b.mainFrame = frame();
  jobs.forEach(job => job.resolve('late'));
  for (const reply of await Promise.all([first, second])) assert.deepEqual(reply, { status: 'cancelled' });
});

test('backend errors and malformed captions stay local and release capacity', async () => {
  const { a, jobs, call } = fixture();
  for (const value of [null, ' ', 'x'.repeat(501), { path: 'private' }, new Error('private')]) {
    const result = call(a, 'describe', 'img1');
    const job = jobs.at(-1);
    if (value instanceof Error) job.reject(value);
    else job.resolve(value);
    assert.deepEqual(await result, { status: 'unavailable' });
  }
  assert.equal(jobs.length, 5);
});

test('aggregate handle limit rejects whole grants and releases on revocation or replacement', async () => {
  const handlers = new Map();
  const grant = install({ handle: (key, fn) => handlers.set(key, fn) }, async handle => handle);
  const a = windowSender(), b = windowSender(), c = windowSender();
  const describe = sender => handlers.get('images:describe')({ sender, senderFrame: sender.mainFrame }, '0');
  const assets = n => new Map(Array.from({ length: n }, (_, i) => [String(i), 'asset']));
  const revoke = grant(a, assets(2048));
  const stale = grant(b, assets(2047));
  grant(c, assets(2));
  assert.deepEqual(await describe(c), { status: 'denied' });
  revoke();
  revoke();
  grant(c, assets(2049));
  assert.deepEqual(await describe(c), { status: 'ok', caption: 'asset' });
  grant(b, assets(1));
  stale();
  grant(a, assets(2047));
  assert.deepEqual(await describe(a), { status: 'denied' });
  grant(a, assets(2046));
  assert.deepEqual(await describe(a), { status: 'ok', caption: 'asset' });
  grant(a, new Map([['0', { rgb: new Uint8Array(3) }]]));
  assert.deepEqual(await describe(a), { status: 'denied' });
});

test('reauthorization removes old listeners and revokes before granting', () => {
  const events = ['did-start-navigation', 'render-process-gone', 'destroyed'];
  const wc = new EventEmitter();
  const win = { webContents: wc };
  const calls = [];
  const authorize = createAuthorizer((sender, id) => {
    assert.equal(sender, wc);
    calls.push(`grant ${id}`);
    return () => calls.push(`revoke ${id}`);
  });
  const first = authorize(win, 1);
  const second = authorize(win, 2);
  assert.deepEqual(events.map(name => wc.listenerCount(name)), [1, 1, 1]);
  first();
  wc.emit('did-start-navigation');
  second();
  assert.deepEqual(events.map(name => wc.listenerCount(name)), [0, 0, 0]);
  assert.deepEqual(calls, ['grant 1', 'revoke 1', 'grant 2', 'revoke 2']);
  const cleanup = authorize(win, 3);
  cleanup();
  cleanup();
  assert.equal(calls.length, 6);
  assert.deepEqual(wc.eventNames(), []);
});

test('selection suppresses stale rejections and reports current transport failures', async () => {
  const { createSelector } = await import('./selection.mjs');
  let rejectOld;
  const select = createSelector({
    describe: id => id === 'old' ? new Promise((_, reject) => { rejectOld = reject; })
      : Promise.resolve({ status: 'ok', caption: 'Synthetic B' }),
    cancel: async () => { throw new Error('transport'); }
  });
  const old = select('old');
  assert.deepEqual(await select('new'), { status: 'ok', caption: 'Synthetic B' });
  rejectOld(new Error('late transport failure'));
  await assert.doesNotReject(old);
  assert.equal(await old, undefined);
  assert.deepEqual(await select(null), { status: 'unavailable' });
});
