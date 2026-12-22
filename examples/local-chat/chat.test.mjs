import test from 'node:test';
import assert from 'node:assert/strict';
import { classify, createTicketSession } from './chat.mjs';

const model = 'demo/toy:small';
const origin = 'http://127.0.0.1:11434';
const inventory = { models: [{ name: model }] };
const message = { role: 'assistant', content: '{"label":"billing"}' };
const answer = { done: true, message };
const response = body => ({ status: 200, json: async () => body });
const failed = (code, stage = 'setup') => ({ ok: false, code, stage });

function fixture(...steps) {
  const calls = [];
  const transport = async (url, init) => {
    calls.push({ url, ...init });
    const step = steps.shift();
    return typeof step === 'function' ? step(init) : step;
  };
  const options = { vendor: 'ollama', model, origin, localOnlyVerified: true, transport };
  return { calls, options };
}

test('deterministic mode is explicit, reproducible and entirely offline', async () => {
  const { calls, options } = fixture();
  const vendor = 'deterministic';
  for (const [ticket, label] of [['invoice', 'billing'], ['printer', 'support'], ['invoice', 'billing']]) {
    assert.deepEqual(await classify(ticket, { ...options, vendor }), { ok: true, label, vendor });
  }
  assert.deepEqual(await classify('invoice'), failed('invalid-config'));
  assert.deepEqual(await classify('free text', options), failed('invalid-ticket'));
  assert.equal(calls.length, 0);
});

test('refuse unapproved routing, unsafe identifiers and ambiguous configuration before I/O', async () => {
  const { calls, options } = fixture();
  for (const origin of ['http://localhost:80', 'https://example.org', 'http://127.1:80',
    'http://127.0.0.1:0', 'http://127.0.0.1:65536', 'http://[::]:80', 'http://127.0.0.1:80@host',
    'http://user@127.0.0.1:80', 'http://127.0.0.1:80/', 'http://127.0.0.1:80?x', 'http://2130706433:80']) {
    assert.deepEqual(await classify('invoice', { ...options, origin }), failed('untrusted'));
  }
  for (const localOnlyVerified of [false, undefined, 'true']) {
    assert.deepEqual(await classify('invoice', { ...options, localOnlyVerified }), failed('untrusted'));
  }
  for (const model of ['toy:cloud', 'toy-REMOTE']) {
    assert.deepEqual(await classify('invoice', { ...options, model }), failed('remote-model'));
  }
  for (const model of ['', '../toy', 'https://host', 'C:\\models\\toy', undefined]) {
    assert.deepEqual(await classify('invoice', { ...options, model }), failed('invalid-model'));
  }
  for (const patch of [{ vendor: 'auto' }, { transport: undefined }, { timeoutMs: Infinity }, { signal: {} }]) {
    assert.deepEqual(await classify('invoice', { ...options, ...patch }), failed('invalid-config'));
  }
  assert.equal(calls.length, 0);
});

for (const vendor of ['ollama', 'llama.cpp', 'lm-studio']) {
  test(`${vendor}: exact inventory and one non-streaming chat`, async () => {
    const native = vendor === 'ollama';
    const root = native ? origin : 'http://[::1]:1234';
    const { calls, options } = fixture(
      response(native ? inventory : { data: [{ id: model }] }),
      response(native ? answer : { choices: [{ message, finish_reason: 'stop' }] }),
    );
    assert.deepEqual(await classify('printer', { ...options, vendor, origin: root }),
      { ok: true, vendor, label: 'billing' }); // deliberately different from fallback
    assert.deepEqual(calls.map(c => [c.method, c.url]), [
      ['GET', root + (native ? '/api/tags' : '/v1/models')],
      ['POST', root + (native ? '/api/chat' : '/v1/chat/completions')],
    ]);
    for (const call of calls) {
      assert.equal(call.redirect, 'error');
      assert.equal(call.credentials, 'omit');
      assert.equal(call.cache, 'no-store');
    }
    assert.equal(calls[0].body, undefined);
    assert.deepEqual(calls[1].headers, { 'Content-Type': 'application/json' });
    const body = JSON.parse(calls[1].body);
    assert.match(body.messages[0].content, /demo printer/);
    assert.deepEqual(body, { model, stream: false, messages: [{ role: 'user', content: body.messages[0].content }] });
  });
}

test('missing, ambiguous, malformed, remote and redirected inventories stop before chat', async () => {
  for (const [reply, code] of [
    [response({ models: [{ name: 'another' }] }), 'model-missing'],
    [response({ models: [{ name: model }, { name: model }] }), 'invalid-response'],
    [response({ models: [{}] }), 'invalid-response'],
    [response({ models: [{ name: model, remote_model: 'toy' }] }), 'remote-model'],
    [response({ models: [{ name: model, remote_host: 'example.org' }] }), 'remote-model'],
    [{ ...response(inventory), redirected: true }, 'untrusted'],
    [{ ...response(inventory), url: 'http://example.org' }, 'untrusted'],
    [{ status: 404 }, 'http-error'],
  ]) {
    const { calls, options } = fixture(reply);
    assert.deepEqual(await classify('invoice', options), failed(code, 'inventory'));
    assert.equal(calls.length, 1);
  }
});

test('no retry, provider switch, raw error disclosure or fallback after dispatch', async () => {
  for (const [reply, code] of [
    [() => { throw Error('private detail'); }, 'transport-error'],
    [{ status: 503 }, 'http-error'],
    [{ status: 200, json() { throw Error('bad JSON'); } }, 'invalid-response'],
    [response({ error: 'server detail' }), 'invalid-response'],
    [response({ ...answer, done: false }), 'invalid-output'],
    [response({ ...answer, done_reason: 'length' }), 'invalid-output'],
    ...[{ role: 'user' }, { tool_calls: [{}] }, { content: 'billing' }, { content: null },
      { content: '{"label":"other"}' }, { content: '{"label":"billing","extra":1}' }]
      .map(patch => [response({ done: true, message: { ...message, ...patch } }), 'invalid-output']),
  ]) {
    const { calls, options } = fixture(response(inventory), reply);
    assert.deepEqual(await classify('invoice', options), failed(code, 'chat'));
    assert.equal(calls.length, 2);
  }
});

test('compatible protocol rejects truncated output and unlisted IDs', async () => {
  for (const data of [[], [{ id: model }]]) {
    const { calls, options } = fixture(response({ data }), response({ choices: [{ message, finish_reason: 'length' }] }));
    assert.deepEqual(await classify('invoice', { ...options, vendor: 'lm-studio' }), data.length
      ? failed('invalid-output', 'chat') : failed('model-missing', 'inventory'));
    assert.equal(calls.length, 1 + data.length);
  }
});

test('abort before dispatch, while reading inventory, or after POST', async () => {
  for (const stage of ['setup', 'inventory', 'chat']) {
    const controller = new AbortController();
    const abort = () => controller.abort();
    if (stage === 'setup') abort();
    const { calls, options } = fixture({ status: 200, json() {
      if (stage === 'inventory') abort();
      return inventory;
    } }, () => { abort(); return response(answer); });
    assert.deepEqual(await classify('invoice', { ...options, signal: controller.signal }), failed('cancelled', stage));
    assert.equal(calls.length, ['setup', 'inventory', 'chat'].indexOf(stage));
    for (const call of calls) assert.equal(call.signal.aborted, true);
  }
});

test('deadline covers body reads even if transport ignores abort; late inventory cannot trigger POST', async () => {
  let release;
  const pending = new Promise(resolve => { release = resolve; });
  const { calls, options } = fixture({ status: 200, json: () => pending });
  assert.deepEqual(await classify('invoice', { ...options, timeoutMs: 5 }), failed('timeout', 'inventory'));
  assert.equal(calls[0].signal.aborted, true);
  release(inventory);
  await new Promise(resolve => setImmediate(resolve));
  assert.equal(calls.length, 1);
});

const unavailable = failed('recovery-unavailable');

for (const vendor of ['ollama', 'llama.cpp', 'lm-studio']) {
  test(`${vendor}: review a ticket queue, contrast offline labels and roll back failed suggestion`, async () => {
    const native = vendor === 'ollama';
    const list = response(native ? inventory : { data: [{ id: model }] });
    const reply = response(native ? answer : { choices: [{ message, finish_reason: 'stop' }] });
    const { options, calls } = fixture(list, reply, list, { status: 503 }, list, reply);
    options.vendor = vendor;
    const batch = createTicketSession(options);
    options.vendor = 'deterministic'; // changing host preferences cannot reroute this batch
    const suggestions = [];
    for (const ticket of ['printer', 'invoice']) {
      const result = await batch.send(ticket);
      if (!result.ok) {
        assert.deepEqual(result, failed('http-error', 'chat'));
        break; // operator review, not an automatic retry
      }
      suggestions.push({ ticket, vendor: result.vendor, label: result.label });
    }
    assert.deepEqual(suggestions, [{ ticket: 'printer', vendor, label: 'billing' }]);
    assert.equal((await classify('printer', options)).label, 'support');
    assert.deepEqual(batch.history(), suggestions);
    assert.deepEqual(batch.recoverOffline(), unavailable);
    assert.equal(calls.length, 4);
    batch.history()[0].label = 'untrusted';
    await batch.send('printer');
    const sent = JSON.parse(calls[5].body).messages;
    assert.deepEqual(sent, [JSON.parse(calls[1].body).messages[0], message, sent[0]]);
    batch.clear();
    assert.deepEqual(batch.history(), []);
  });
}

test('retain whole turns, prune oldest pairs for the exact serialized budget, refuse before GET', async () => {
  const { options, calls } = fixture(...Array(8).fill([response(inventory), response(answer)]).flat());
  const session = createTicketSession(options, { maxTurns: 2 });
  for (const ticket of ['invoice', 'printer', 'invoice', 'printer']) await session.send(ticket);
  assert.deepEqual(session.history().map(t => t.ticket), ['invoice', 'printer']);
  const messages = JSON.parse(calls[7].body).messages;
  assert.deepEqual(messages.map(m => m.role), ['user', 'assistant', 'user', 'assistant', 'user']);
  assert.match(messages[0].content, /demo printer/);
  const maxBytes = Buffer.byteLength(calls[1].body);
  const tight = createTicketSession(options, { maxBytes });
  await tight.send('printer');
  await tight.send('invoice');
  assert.equal(calls[11].body, calls[1].body);
  const small = createTicketSession(options, { maxBytes: maxBytes - 1 });
  assert.deepEqual(await small.send('invoice'), failed('request-too-large'));
  assert.deepEqual(await small.send('arbitrary text'), failed('invalid-ticket'));
  assert.equal(calls.length, 12);
  for (const settings of [{ maxTurns: 0 }, { maxTurns: 13 }, { maxBytes: 4097 }, { maxBytes: NaN }]) {
    assert.throws(() => createTicketSession(options, settings), TypeError);
  }
});

test('manual recovery consumes only the latest missing-model or disconnected inventory once', async () => {
  const { options, calls } = fixture(response({ models: [] }), () => { throw Error(); },
    response({ models: [] }), response({ models: [] }), response(inventory), response(answer));
  const session = createTicketSession(options);
  for (const code of ['model-missing', 'transport-error']) {
    assert.deepEqual(await session.send('printer'), failed(code, 'inventory'));
    assert.deepEqual(session.recoverOffline(), { ok: true, vendor: 'deterministic', ticket: 'printer', label: 'support' });
    assert.deepEqual(session.recoverOffline(), unavailable);
  }
  assert.deepEqual(session.history(), []);
  assert.equal(calls.length, 2);
  await session.send('printer');
  session.clear();
  assert.deepEqual(session.recoverOffline(), unavailable);
  await session.send('printer');
  await session.send('invoice');
  assert.deepEqual(session.recoverOffline(), unavailable);
  assert.equal(calls.length, 6);
});

test('trust failures, HTTP denials and model refusals are terminal for the turn', async () => {
  for (const [steps, code, stage] of [
    [[response({ models: [{ name: model, cloud: true }] })], 'remote-model', 'inventory'],
    [[{ status: 403 }], 'http-error', 'inventory'],
    [[{ ...response(inventory), redirected:true }], 'untrusted', 'inventory'],
    [[response(inventory), response({ done: true, message: { ...message, refusal: 'no' } })], 'invalid-output', 'chat'],
  ]) {
    const { options, calls } = fixture(...steps);
    const session = createTicketSession(options);
    assert.deepEqual(await session.send('printer'), failed(code, stage));
    assert.deepEqual(session.recoverOffline(), unavailable);
    assert.deepEqual(session.history(), []);
    assert.equal(calls.length, steps.length);
  }
});

test('clear cancels a pending POST; ignored abort and late completion cannot overwrite replacement', async () => {
  let release, started;
  const posted = new Promise(resolve => { started = resolve; });
  const pending = new Promise(resolve => { release = resolve; });
  const { options, calls } = fixture(response(inventory), () => { started(); return pending; },
    response(inventory), response(answer));
  const session = createTicketSession(options);
  const old = session.send('printer');
  await posted;
  assert.deepEqual(await session.send('invoice'), failed('busy'));
  session.clear();
  const replacement = session.send('invoice');
  assert.deepEqual(await old, failed('cancelled', 'chat'));
  assert.equal(calls[1].signal.aborted, true);
  assert.equal((await replacement).ok, true);
  release(response(answer));
  await new Promise(resolve => setImmediate(resolve));
  assert.deepEqual(session.history().map(t => t.ticket), ['invoice']);
  assert.deepEqual(session.recoverOffline(), unavailable);
  assert.equal(calls.length, 4);
});

test('cancel suppresses even a resolved offline result without losing committed history', async () => {
  const session = createTicketSession({ vendor: 'deterministic' });
  await session.send('invoice');
  const stale = session.send('printer');
  session.cancel();
  assert.deepEqual(await stale, failed('cancelled'));
  assert.deepEqual(session.history(), [{ ticket: 'invoice', vendor: 'deterministic', label: 'billing' }]);
});

test('only a pre-chat deadline permits manual recovery; neither deadline replays work', async () => {
  for (const stage of ['inventory', 'chat']) {
    let release;
    const pending = new Promise(resolve => { release = resolve; });
    const slow = { status: 200, json: () => pending };
    const { options, calls } = stage === 'inventory' ? fixture(slow) : fixture(response(inventory), slow);
    const session = createTicketSession({ ...options, timeoutMs: 10 });
    assert.deepEqual(await session.send('invoice'), failed('timeout', stage));
    assert.deepEqual(session.recoverOffline(), stage === 'inventory'
      ? { ok: true, vendor: 'deterministic', ticket: 'invoice', label: 'billing' } : unavailable);
    release(stage === 'inventory' ? inventory : answer);
    await new Promise(resolve => setImmediate(resolve));
    assert.deepEqual(session.history(), []);
    assert.equal(calls.length, stage === 'inventory' ? 1 : 2);
  }
});
