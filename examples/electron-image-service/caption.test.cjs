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
    return { cleanup, describe: (...args) => call('describe', ...args), cancel: () => call('cancel') };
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

const windows = {
  platform: 'win32', arch: 'arm64', resourcesPath: 'C:\\Program Files\\Editor\\resources',
  preferWindows: true, makePreview: id => preview(Number(id))
};
const ready = { platform: 'win32', arch: 'arm64', protocol: 1, verified: true, localOnly: true, ready: true };

test('portable packages keep their executable layout and never inspect Windows providers', async () => {
  for (const [platform, resourcesPath, root, executable, preferWindows] of [
    ['darwin', '/Applications/Editor.app/Contents/Resources', '/Applications/Editor.app/Contents/Resources/caption/', 'node', true],
    ['linux', '/opt/editor/resources', '/opt/editor/resources/caption/', 'node', true],
    ['win32', windows.resourcesPath, `${windows.resourcesPath}\\caption\\`, 'node.exe', false]
  ]) {
    const events = [];
    const editor = host({ ...windows, platform, resourcesPath, preferWindows,
      verifyWindows() { events.push('unexpected probe'); },
      load(file) {
        events.push(file);
        return { createCaptioner(config) {
          events.push(config);
          return (image, options) => { events.push(options.device); return 'portable'; };
        } };
      }
    })();
    assert.deepEqual(await editor.describe('0'), { status: 'ok', caption: 'portable' });
    assert.deepEqual(events, [`${root}caption.cjs`, { enabled: true, nodePath: root + executable }, 'cpu']);
    editor.cleanup();
  }
});

test('invalid roots and opt-out skip both packs and decode', async () => {
  let calls = 0;
  const count = () => { calls++; };
  for (const settings of [{ optedIn: false }, ...['resources', '\\resources', '\\\\server\\share',
    'C:\\editor\\app.ASAR\\resources', 'C:\\editor\\..\\other'].map(resourcesPath => ({ resourcesPath }))]) {
    const editor = host({ ...windows, ...settings, verifyWindows: count, makePreview: count, load: count })();
    assert.deepEqual(await editor.describe('0'), { status: 'unavailable' });
    editor.cleanup();
  }
  assert.equal(calls, 0);
});

test('missing Windows pack requires explicit fallback permission and a qualified CPU pack', async () => {
  for (const policy of [{}, { allowCpu: false }, { allowCpu: 'true' }, { allowCpu: true }]) {
    const events = [];
    const editor = host({ ...windows, ...policy, verifyWindows: () => undefined,
      verifyCpu(root) { events.push(root); return ready; },
      load() { events.push('load'); return { createCaptioner: () => (_, options) => options.device }; },
      makePreview() { events.push('decode'); return preview(0); }
    })();
    const approved = policy.allowCpu === true;
    assert.deepEqual(await editor.describe('0'), approved ? { status: 'ok', caption: 'cpu' } : { status: 'unavailable' });
    assert.deepEqual(events, approved ? [`${windows.resourcesPath}\\caption`, 'load', 'decode'] : []);
    editor.cleanup();
  }
});

test('permission alone cannot activate an unqualified CPU fallback', async () => {
  let calls = 0;
  const count = () => { calls++; };
  for (const verifyCpu of [undefined, () => { throw new Error('missing'); },
    ...[{ arch: 'x64' }, { platform: 'darwin' }, { protocol: 2 }, { verified: false },
      { localOnly: false }, { ready: false }].map(change => () => ({ ...ready, ...change }))]) {
    const editor = host({ ...windows, allowCpu: true, verifyCpu, load: count, makePreview: count })();
    assert.deepEqual(await editor.describe('0'), { status: 'unavailable' });
    editor.cleanup();
  }
  assert.equal(calls, 0);
});

test('failed Windows qualification uses approved CPU only at startup or stays disabled', async () => {
  for (const verifyWindows of [undefined, () => { throw new Error('missing native DLL'); },
    ...[{ arch: 'x64' }, { platform: 'darwin' }, { protocol: 2 }, { verified: false },
      { localOnly: false }, { ready: 'pending' }].map(change => () => ({ ...ready, ...change }))]) {
    for (const allowCpu of [true, false]) {
      let loads = 0, decodes = 0;
      const editor = host({ ...windows, verifyWindows, allowCpu, verifyCpu: () => ready,
        load() { loads++; return { createCaptioner: () => (image, options) => options.device }; },
        makePreview() { decodes++; return preview(0); }
      })();
      assert.deepEqual(await editor.describe('0'), allowCpu ? { status: 'ok', caption: 'cpu' } : { status: 'unavailable' });
      assert.deepEqual([loads, decodes], allowCpu ? [1, 1] : [0, 0]);
      editor.cleanup();
    }
  }
});

test('Windows selection dispatches bounded pixels once; worker failure never replays on CPU', async () => {
  const roots = [], starts = [];
  let loads = 0, decodes = 0;
  const editor = host({ ...windows, allowCpu: true, verifyCpu(root) { roots.push(root); return ready; },
    verifyWindows(root) { roots.push(root); return ready; },
    load() { loads++; },
    makePreview(id) { decodes++; return id === '4' ? { ...preview(0), height: 1025 } : preview(Number(id)); },
    spawnWorker(file, args, options) {
      starts.push([file, args, options.execPath]);
      // Substitute only the executable and worker, keeping the actual IPC supervisor.
      return fork(config.worker, args, { ...options, execPath: process.execPath });
    }
  })();
  assert.deepEqual(await editor.describe('0', 'windows'), { status: 'denied' });
  assert.deepEqual(await editor.describe('unknown'), { status: 'denied' });
  assert.equal(decodes, 0);
  assert.deepEqual(await editor.describe('4'), { status: 'unavailable' });
  assert.equal(starts.length, 0);
  assert.deepEqual(await editor.describe('2'), { status: 'unavailable' });
  assert.deepEqual(await editor.describe('0'), { status: 'ok', caption: 'synthetic' });
  const root = `${windows.resourcesPath}\\caption-windows\\arm64`;
  assert.deepEqual(roots, [root]);
  assert.deepEqual(starts, Array(2).fill([`${root}\\worker.cjs`, [], `${root}\\node.exe`]));
  assert.deepEqual([loads, decodes], [0, 3]);
  editor.cleanup();
});

test('a missing Windows executable after qualification fails locally without changing providers', async () => {
  let loads = 0, starts = 0;
  const editor = host({ ...windows, verifyWindows: () => ready, allowCpu: true, verifyCpu: () => ready,
    load() { loads++; },
    spawnWorker(file, args, options) {
      starts++;
      return fork(config.worker, args, { ...options, execPath: join(__dirname, 'absent-node') });
    }
  })();
  for (const id of ['0', '1']) assert.deepEqual(await editor.describe(id), { status: 'unavailable' });
  assert.deepEqual([starts, loads], [2, 0]);
  editor.cleanup();
});

test('Windows provider keeps both slots until close even after revocation and cancellation', async () => {
  const children = [], images = [];
  const open = host({ ...windows, allowCpu: false, arch: 'x64', verifyWindows: () => ({ ...ready, arch: 'x64' }),
    spawnWorker() {
      const child = new EventEmitter();
      child.kill = signal => { child.stopped = signal; return false; };
      child.send = image => images.push(image);
      children.push(child);
      return child;
    }
  });
  const a = open(), b = open(), c = open();
  const first = a.describe('0'), second = b.describe('1');
  await Promise.resolve();
  try {
    a.cleanup();
    b.cancel();
    assert.deepEqual(children.map(child => child.stopped), ['SIGKILL', 'SIGKILL']);
    assert.deepEqual(images[0], { width: 1, height: 1, rgb: new Uint8Array(3) });
    children[0].emit('message', 'stale');
    assert.deepEqual(await c.describe('0'), { status: 'busy' });
  } finally {
    for (const child of children) child.emit('close', 0);
    b.cleanup();
    c.cleanup();
  }
  assert.deepEqual(await Promise.all([first, second]), [{ status: 'cancelled' }, { status: 'cancelled' }]);
});
