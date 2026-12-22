import test from 'node:test';
import assert from 'node:assert/strict';
import { classify } from './chat.mjs';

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
