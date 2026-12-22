import test from 'node:test';
import assert from 'node:assert/strict';
import { createCaptionSession } from './captions.mjs';

const selection = { account: 'desk', item: 'clock', revision: 'v1' };
const ok = caption => ({ status: 'ok', caption });
const unavailable = { status: 'unavailable' };
const fail = () => { throw new Error('private diagnostic'); };

function fixture() {
  const live = { ...selection, allowed: true, manual: 'Saved' };
  const events = [], jobs = [];
  const callbacks = {
    current: () => live,
    publish: value => events.push(value),
    describe: (target, options) => new Promise((resolve, reject) => {
      jobs.push({ target, ...options, resolve, reject });
    })
  };
  const session = createCaptionSession({
    current: () => callbacks.current(),
    publish: value => callbacks.publish(value),
    describe: (...args) => callbacks.describe(...args)
  });
  return { ...session, live, events, jobs, callbacks };
}

test('same selection gets fresh ownership; late success, refusal and failure cannot touch newer text', async () => {
  const { request, events, jobs, live } = fixture();
  const old = [request(selection), request(selection), request(selection)];
  const latest = request(selection);
  assert.deepEqual(await Promise.all(old), Array(3).fill('cancelled'));
  assert.equal(new Set(jobs.map(job => job.token)).size, 4);
  assert.deepEqual(jobs.map(job => job.signal.aborted), [true, true, true, false]);
  jobs[3].resolve(ok('  manual  '));
  assert.equal(await latest, 'shown');
  jobs[0].resolve(ok('old'));
  jobs[1].resolve({ status: 'denied' });
  jobs[2].reject(new Error('private'));
  await Promise.resolve();
  assert.deepEqual(events, [null, null, null, null,
    { token: jobs[3].token, source: 'generated', caption: 'manual' }]);
  assert.equal(live.manual, 'Saved');
});

test('only explicit unavailability uses the current authorized edit', async () => {
  const { live, jobs, events, request } = fixture();
  for (const text of [' Edited ', '', '  ', 1, 'a'.repeat(501)]) {
    const task = request(selection);
    assert.equal(events.at(-1), null);
    live.manual = text;
    jobs.at(-1).resolve(unavailable);
    const status = await task;
    if (text === ' Edited ') {
      assert.equal(status, 'shown');
      assert.deepEqual(events.at(-1), { source: 'manual', caption: 'Edited', token: jobs[0].token });
    } else {
      assert.equal(status, 'blank');
      assert.equal(events.at(-1), null);
    }
  }
});

test('generated and manual captions normalize edge whitespace consistently', async () => {
  for (const manual of [false, true]) {
    for (const text of ['\uFEFF A clock \u0085', '\uFEFF\u0085']) {
      const { live, jobs, events, request } = fixture();
      live.manual = text;
      const task = request(selection);
      jobs[0].resolve(manual ? unavailable : ok(text));
      if (text.includes('clock')) {
        assert.equal(await task, 'shown');
        assert.equal(events.at(-1).caption, 'A clock');
      } else {
        assert.equal(await task, 'blank');
        assert.deepEqual(events, [null]);
      }
    }
  }
});

test('strict reply shape, no partials, fallback or retries on failure', async () => {
  const { jobs, events, request } = fixture();
  const replies = [null, undefined, [], 'unavailable', {}, ...['busy', 'denied', 'cancelled', 'partial',
    'failed'].map(status => ({ status, caption: 'discard' })), { ...unavailable, caption: '' },
    { ...unavailable, error: 'private' }, { ...ok('fragment'), complete: false },
    { get status() { return 'unavailable'; } }, Object.create(unavailable),
    ok(42), ok(''), ok('\t'), ok(' '.repeat(500) + 'x')];
  for (const reply of replies) {
    const task = request(selection);
    jobs.at(-1).resolve(reply);
    assert.equal(await task, 'blank');
  }
  assert.equal(jobs.length, replies.length);
  assert.deepEqual(events, replies.map(() => null));
});

test('exact live identity and literal permission required at dispatch and display', async () => {
  for (const change of [{ account: 'Desk' }, { revision: 'v2' }, { item: 'sign' },
    { allowed: false }, { allowed: 1 }, { allowed: undefined }]) {
    for (const reply of [ok('generated'), unavailable]) {
      const { live, jobs, events, request } = fixture();
      const task = request(selection);
      Object.assign(live, change);
      jobs[0].resolve(reply);
      assert.equal(await task, 'blank');
      assert.equal(await request(selection), 'blank');
      assert.equal(jobs.length, 1);
      assert.deepEqual(events, [null, null]);
    }
  }
});

test('clearing may change the selection; never dispatch for the replacement implicitly', async () => {
  const { request, callbacks, live, jobs } = fixture();
  callbacks.publish = () => { live.revision = 'v2'; };
  assert.equal(await request(live), 'blank');
  assert.equal(jobs.length, 0);
});

test('reentrant provider cancellation settles before a late rejection, without display', async () => {
  const { request, callbacks, cancel, events } = fixture();
  let rejectLate;
  callbacks.describe = () => {
    cancel();
    return new Promise((resolve, reject) => { rejectLate = reject; });
  };
  assert.equal(await request(selection), 'cancelled');
  rejectLate(new Error('private'));
  await Promise.resolve();
  assert.deepEqual(events, [null, null]);
});

test('bounds, copied dispatch identity and invalid selection supersession', async () => {
  const { live, jobs, events, request } = fixture();
  Object.assign(live, { item: 'a'.repeat(64), account: 'b'.repeat(256), revision: 'c'.repeat(256) });
  const input = { ...live };
  const task = request(input);
  input.item = 'other';
  assert.equal(Object.isFrozen(jobs[0].target), true);
  assert.deepEqual(jobs[0].target, { account: live.account, item: live.item, revision: live.revision });
  jobs[0].resolve(ok('d'.repeat(500)));
  assert.equal(await task, 'shown');
  const pending = request(live);
  for (const invalid of [null, { ...live, item: '../x' }, { ...live, item: 'a'.repeat(65) },
    { ...live, account: ' ' }, { ...live, revision: 'r'.repeat(257) }]) {
    assert.equal(await request(invalid), 'blank');
  }
  assert.equal(await pending, 'cancelled');
  assert.equal(events.at(-1), null);
  assert.equal(jobs.length, 2);
});

test('cancel clears immediately, settles ignored aborts; disposal isolates window lifetime', async () => {
  const a = fixture(), b = fixture();
  const first = a.request(selection), other = b.request(selection);
  a.cancel();
  assert.equal(a.jobs[0].signal.aborted, true);
  assert.equal(await first, 'cancelled');
  assert.equal(b.jobs[0].signal.aborted, false);
  const retry = a.request(selection);
  a.jobs[1].resolve(ok('again'));
  assert.equal(await retry, 'shown');
  a.live.allowed = false;
  a.cancel();
  assert.equal(a.events.at(-1), null);
  a.live.allowed = true;
  const last = a.request(selection);
  a.dispose();
  const count = a.events.length;
  a.dispose();
  a.cancel();
  assert.equal(await last, 'cancelled');
  assert.equal(await a.request(selection), 'cancelled');
  a.jobs[0].resolve(unavailable);
  a.jobs[2].resolve(ok('too late'));
  b.jobs[0].resolve(ok('independent'));
  assert.equal(await other, 'shown');
  assert.equal(b.events.at(-1).caption, 'independent');
  assert.equal(a.events.length, count);
  assert.equal(a.jobs.length, 3);
});

test('callback failures stay private, async authority fails closed and a new action recovers', async () => {
  const { request, callbacks, events } = fixture();
  const initial = { ...callbacks };
  for (const overrides of [{ current: fail }, { current: async () => fail() }, { publish: fail },
    { describe: fail }, { describe: async () => fail() },
    { describe: () => ok('text'), publish: value => { events.push(value); if (value) fail(); } }]) {
    Object.assign(callbacks, initial, overrides);
    assert.equal(await request(selection), 'blank');
    assert.equal(events.at(-1), null);
  }
  Object.assign(callbacks, initial, { describe: () => ok('recovered') });
  assert.equal(await request(selection), 'shown');
  assert.equal(events.at(-1).caption, 'recovered');
});

test('reentrant clear, dispatch check, display check, publish and abort respect newest owner', async () => {
  for (const stage of ['clear', 'dispatch', 'display', 'publish', 'abort']) {
    const { callbacks, request, jobs, live, events } = fixture();
    let newer, reads = 0;
    function restart(at) {
      if (stage !== at || newer) return;
      newer = true;
      newer = request(selection);
    }
    callbacks.publish = value => { events.push(value); restart(value ? 'publish' : 'clear'); };
    callbacks.current = () => { restart(++reads === 1 ? 'dispatch' : 'display'); return live; };
    const first = request(selection);
    if (stage === 'abort') {
      jobs[0].signal.addEventListener('abort', () => restart('abort'));
      assert.equal(await request(selection), 'cancelled');
    } else if (!newer) jobs[0].resolve(ok('first'));
    assert.equal(await first, 'cancelled');
    assert.equal(jobs.length, ['clear', 'dispatch'].includes(stage) ? 1 : 2);
    assert.equal(events.at(-1), null);
    jobs.at(-1).resolve(ok('newest'));
    assert.equal(await newer, 'shown');
    assert.equal(events.at(-1).caption, 'newest');
  }
});
