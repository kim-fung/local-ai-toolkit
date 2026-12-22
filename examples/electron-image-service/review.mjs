// Run with Node. Only the transport, editor state and local worker are synthetic.
import assert from 'node:assert/strict';
import { createCaptionSession } from '../../src/javascript/captions.mjs';
import { install } from './service.cjs';

const handlers = new Map();
const jobs = [];
const responses = [];
const grant = install({ handle: (name, handler) => handlers.set(name, handler) },
  (handle, { signal }) => new Promise((resolve, reject) => {
    jobs.push({ handle, signal, resolve, reject }); // Deliberately ignores abort.
  }));

function openEditor(providerReady) {
  const senderFrame = { origin: 'app://editor', url: 'app://editor/index.html' };
  const sender = { mainFrame: senderFrame, isDestroyed: () => false };
  const invoke = (name, ...args) => handlers.get(name)({ sender, senderFrame }, ...args);
  const selection = { account: 'demo', item: 'clock', revision: 'v1' };
  const revoke = grant(sender, new Map([['clock', 'demo_clock_v1']]));
  const editor = { allowed: true, manual: 'A clock', preview: null };
  const session = createCaptionSession({
    current: () => ({ ...selection, allowed: editor.allowed, manual: editor.manual }),
    publish: preview => { editor.preview = preview; },
    async describe({ item }, { signal }) {
      // Explicit local capability snapshot, not a guess based on a worker error.
      if (providerReady === false) return { status: 'unavailable' };
      if (providerReady !== true) return { status: 'failed' };
      const stop = () => { Promise.resolve(invoke('images:cancel')).catch(() => {}); };
      signal.addEventListener('abort', stop, { once: true });
      try {
        const response = invoke('images:describe', item);
        responses.push(response); // Test harness can await even superseded IPC.
        const reply = await response;
        // The service also uses unavailable for invalid output and worker failure.
        return reply.status === 'unavailable' ? { status: 'failed' } : reply;
      } finally {
        signal.removeEventListener('abort', stop);
      }
    }
  });
  return {
    editor, suggest: () => session.request(selection),
    close() {
      editor.allowed = false;
      session.dispose();
      revoke();
    }
  };
}

const windowA = openEditor(true);
const windowB = openEditor(false);
const manual = windowB.suggest();
windowB.editor.manual = 'A round clock';
assert.equal(await manual, 'shown');
assert.equal(windowB.editor.preview.source, 'manual');
assert.equal(windowB.editor.preview.caption, 'A round clock');

const first = windowA.suggest();
const second = windowA.suggest();
assert.equal(jobs[0].signal.aborted, true);
assert.equal(await first, 'cancelled');
jobs[1].resolve('Clock face');
assert.equal(await second, 'shown');
jobs[0].resolve('Stale');
assert.equal((await responses[0]).status, 'cancelled');
assert.equal(windowA.editor.preview.caption, 'Clock face');
assert.equal(windowA.editor.manual, 'A clock');

const failure = windowA.suggest();
assert.equal(windowA.editor.preview, null);
jobs[2].reject(new Error('synthetic private diagnostic'));
assert.equal(await failure, 'blank');
assert.equal(windowA.editor.preview, null);
const retry = windowA.suggest(); // Explicit new user action, not automatic retry.
jobs[3].resolve('Round dial');
assert.equal(await retry, 'shown');
const pending = windowA.suggest();
windowA.close();
assert.equal(await pending, 'cancelled');
jobs[4].resolve('Too late');
assert.equal((await responses[4]).status, 'cancelled');
assert.equal(await windowA.suggest(), 'cancelled');
assert.equal(windowA.editor.preview, null);
assert.equal(windowB.editor.preview.caption, 'A round clock');
windowB.close();
assert.equal(windowB.editor.preview, null);
console.log('Synthetic caption review passed.');
