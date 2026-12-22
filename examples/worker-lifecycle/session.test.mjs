import test from 'node:test';
import assert from 'node:assert/strict';
import { createSession } from './session.mjs';

function gate() {
  let resolve, reject;
  const promise = new Promise((yes, no) => { resolve = yes; reject = no; });
  return { promise, resolve, reject };
}
const tick = () => new Promise(resolve => setImmediate(resolve));
const worker = (run = text => text, dispose = () => {}) => ({ run, dispose });

test('a stalled open cannot strand the next action; release the old handle once', async () => {
  const first = gate();
  let opens = 0, releases = 0, runs = 0;
  const app = createSession(() => ++opens === 1 ? first.promise : worker());
  const stale = app.request('first');
  assert.equal(await app.request('second'), 'ready');
  assert.equal(await stale, 'superseded');
  first.resolve(worker(() => runs++, () => releases++));
  await tick();
  assert.deepEqual([runs, releases, app.snapshot().value, app.snapshot().allocated], [0, 1, 'second', 0]);
});

test('timeout is independent of native termination and capacity stays bounded', async () => {
  const pending = gate();
  let opens = 0;
  const app = createSession(() => { opens++; return pending.promise; }, { capacity: 1, startupMs: 5 });
  assert.equal(await app.request('x'), 'timeout');
  for (let i = 0; i < 100; i++) assert.equal(await app.request('x'), 'busy');
  assert.equal(opens, 1);
  pending.reject(Error('sensitive'));
  await tick();
  assert.deepEqual(app.snapshot(), { status: 'busy', allocated: 0, failedReleases: 0 });
});

test('expired inference drains before disposal, even after close', async () => {
  const delayed = gate();
  let releases = 0;
  const app = createSession(() => worker(() => delayed.promise, () => releases++), { inferenceMs: 5 });
  assert.equal(await app.request('x'), 'timeout');
  app.close();
  assert.equal(releases, 0);
  delayed.resolve('late');
  await tick();
  assert.equal(releases, 1);
  assert.equal(await app.request('more'), 'closed');
  assert.equal(app.snapshot().value, undefined);
});

test('same input after clear survives late failures', async () => {
  const delayed = gate();
  let signal;
  const app = createSession(() => worker((text, current) => {
    if (signal) return text;
    signal = current;
    return delayed.promise;
  }));
  const old = app.request('same');
  await tick();
  app.clear();
  assert.equal(signal.aborted, true);
  assert.equal(await old, 'idle');
  assert.equal(await app.request('same'), 'ready');
  delayed.reject(Error('sensitive'));
  await tick();
  assert.equal(app.snapshot().value, 'same');
});

test('failed cleanup reserves capacity; invalid handles cannot run', async () => {
  let runs = 0;
  const app = createSession(() => ({ run() { runs++; } }), { capacity: 1 });
  assert.equal(await app.request('x'), 'unavailable');
  assert.equal(await app.request('x'), 'busy');
  assert.deepEqual([runs, app.snapshot().failedReleases], [0, 1]);
});

test('a synchronous clear during replacement cancels both intents', async () => {
  const pending = gate();
  let opens = 0;
  const app = createSession(signal => {
    signal.addEventListener('abort', () => app.clear());
    return ++opens === 1 ? pending.promise : worker();
  });
  const old = app.request('a');
  const next = app.request('b');
  pending.resolve(worker());
  assert.equal(await old, 'superseded');
  assert.equal(await next, 'superseded');
  await tick();
  assert.equal(opens, 1);
  assert.deepEqual(app.snapshot(), { status: 'idle', allocated: 0, failedReleases: 0 });
});

test('a synchronous close on cancellation prevents reopening', async () => {
  const pending = gate();
  const app = createSession(signal => {
    signal.addEventListener('abort', () => app.close());
    return pending.promise;
  });
  const old = app.request('a');
  assert.equal(await app.request('b'), 'closed');
  assert.equal(await old, 'superseded');
  pending.resolve(worker());
  await tick();
  assert.equal(app.snapshot().allocated, 0);
});
