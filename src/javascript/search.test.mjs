import test from 'node:test';
import assert from 'node:assert/strict';
import { search } from './search.mjs';

function state() {
  return {
    requestId: 'request', account: 'account', revision: 'revision',
    passages: [{ id: ' A ', text: '  Solar panel guide  ' }, { id: 'a', text: 'Lunch menu' }]
  };
}

test('keyword hit preserves exact strings and snapshot order despite reorder and unrelated edit', async () => {
  const live = state();
  live.passages.reverse();
  live.passages[0].text = 'Another solar guide';
  const result = await search('GUIDE solar', state(), () => live);
  assert.deepEqual(result, state().passages[0]);
  assert.notEqual(result, live.passages[1]);
  assert.equal(await search('guide lunch', state(), state), null);
});

test('blank query and empty snapshot skip dispatch', async () => {
  for (const query of ['', ' \n\t']) assert.equal(await search(query, state(), assert.fail), null);
  assert.equal(await search('solar', { ...state(), passages: [] }, assert.fail), null);
});

test('invalid initial state rejects; malformed live state fails closed', async () => {
  const invalid = [null, {}, { ...state(), passages: Array(1) },
    { ...state(), passages: Array(2).fill(state().passages[0]) },
    { ...state(), passages: Array.from({ length: 257 }, (_, i) => ({ id: String(i), text: 'solar' })) }];
  for (const field of ['requestId', 'account', 'revision', 'id', 'text']) {
    for (const value of [null, 1, '  ', '😀'.repeat(field === 'text' ? 2048 : 128) + 'x']) {
      const bad = state();
      const target = field in bad ? bad : bad.passages[1];
      target[field] = value;
      invalid.push(bad);
    }
  }
  for (const bad of invalid) {
    await assert.rejects(search('solar', bad, state), TypeError);
    assert.equal(await search('solar', state(), () => bad), null);
  }
  for (const query of [null, 12, 'x'.repeat(4097)]) await assert.rejects(search(query, state(), state), TypeError);
  await assert.rejects(search('solar', state(), null), TypeError);
});

test('inclusive limits count UTF-16 units', async () => {
  const snapshot = state();
  const text = '😀'.repeat(2048);
  snapshot.passages = Array.from({ length: 256 }, (_, i) => ({ id: String(i).padStart(256), text }));
  assert.deepEqual(await search(text, snapshot, () => snapshot), snapshot.passages[0]);
});

test('revoked or changed hit and identity changes fail both at dispatch and on return', async () => {
  for (const change of [s => s.passages.shift(), s => { s.passages[0].text += ' '; },
    s => { s.passages[0].id = 'A'; }, ...['account', 'requestId', 'revision'].map(key => s => { s[key] += ' '; })]) {
    const live = state();
    const pending = search('solar', state(), () => live);
    change(live);
    assert.equal(await pending, null);
    assert.equal(await search('solar', state(), () => live), null);
  }
});

test('snapshot copied before host callback and asynchronous encoding', async () => {
  const snapshot = state();
  const seen = [];
  const result = await search('solar', snapshot, () => {
    snapshot.passages[0].text = 'edited';
    snapshot.passages.reverse();
    return state();
  }, { encode: async text => { seen.push(text); return [1]; }, minimum: 1 });
  assert.deepEqual(seen, ['solar', ...state().passages.map(p => p.text)]);
  assert.deepEqual(result, state().passages[0]);
});

test('semantic search requires explicit options and never falls back to keywords', async () => {
  const encode = text => text === 'solar' ? [1, 0] : [0, 1];
  for (const options of [{ minimum: 0 }, { encode }, { encode: true, minimum: 0 }, { signal: {} },
    ...[NaN, Infinity, -1.1, 1.1, '0'].map(minimum => ({ encode, minimum }))]) {
    await assert.rejects(search('solar', state(), state, options), TypeError);
  }
  assert.equal(await search('solar', state(), state, { encode, minimum: 0.1 }), null);
  assert.deepEqual(await search('solar', state(), state, { encode, minimum: 0 }), state().passages[0]);
  await assert.rejects(search('solar', state(), state, { encode: () => [0], minimum: 0 }), /Search failed/);
});

test('revocation before dispatch or any encoder call stops disclosure; late hit is discarded', async () => {
  for (let revokeAt = 1; revokeAt <= 5; revokeAt++) {
    let reads = 0;
    const seen = [];
    const current = () => {
      const live = state();
      if (++reads >= revokeAt) live.passages.shift();
      return live;
    };
    const encode = text => { seen.push(text); return [1]; };
    assert.equal(await search('solar', state(), current, { encode, minimum: 1 }), null);
    assert.equal(seen.length, Math.max(0, revokeAt - 2));
  }
});

test('callback and encoder exceptions do not expose private content', async () => {
  const fail = () => { throw new Error('private'); };
  await assert.rejects(search('solar', state(), state, { get encode() { return fail(); } }),
    { message: 'Invalid search options' });
  await assert.rejects(search('solar', state(), fail), { message: 'Search failed' });
  await assert.rejects(search('solar', state(), state, { encode: async () => fail(), minimum: 1 }),
    { message: 'Search failed' });
});

test('asynchronous state reads fail explicitly without leaking a rejected promise', async () => {
  for (const read of [async () => state(), async () => { throw new Error('private'); }]) {
    await assert.rejects(search('solar', state(), read), { message: 'Search failed' });
  }
});

test('cancellation takes precedence over invalid vectors and failed callbacks', async () => {
  for (const mode of ['invalid vector', 'provider failure', 'state failure']) {
    const controller = new AbortController();
    function read() {
      if (mode !== 'state failure') return state();
      controller.abort();
      throw new Error('private');
    }
    const encode = () => {
      controller.abort();
      if (mode === 'provider failure') throw new Error('private');
      return [0];
    };
    await assert.rejects(search('solar', state(), read, { encode, minimum: 0, signal: controller.signal }), { name: 'AbortError' });
  }
});

test('revocation while awaiting the query vector prevents either passage reaching the encoder', async () => {
  const live = state();
  const seen = [];
  const pending = search('solar', state(), () => live, {
    encode: async text => { seen.push(text); return [1]; }, minimum: 1
  });
  live.passages.pop();
  assert.equal(await pending, null);
  assert.deepEqual(seen, ['solar']);
});

test('cancellation before dispatch, during encoding and after the last call rejects without the reason', async () => {
  for (let stop = 0; stop <= 3; stop++) {
    const controller = new AbortController();
    if (!stop) controller.abort('private');
    let calls = 0;
    const encode = async (_, signal) => {
      assert.equal(signal, controller.signal);
      if (++calls === stop) controller.abort('private');
      return [1];
    };
    await assert.rejects(search('solar', state(), state, { encode, minimum: 1, signal: controller.signal }),
      { name: 'AbortError', message: 'Search cancelled' });
    assert.equal(calls, stop);
  }
  const controller = new AbortController();
  const pending = search('solar', state(), state, { signal: controller.signal });
  controller.abort();
  await assert.rejects(pending, { name: 'AbortError' });
});
