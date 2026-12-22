import test from 'node:test';
import assert from 'node:assert/strict';
import { createServer } from 'node:http';
import { once } from 'node:events';
import { spawn } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import { session } from './chat.mjs';

async function fixture(t, handle) {
  const server = createServer(async (req, res) => {
    let raw = '';
    for await (const chunk of req) raw += chunk;
    handle(req.url, res, raw && JSON.parse(raw));
  });
  server.listen(0, '127.0.0.1');
  await once(server, 'listening');
  t.after(() => {
    server.close();
    server.closeAllConnections();
  });
  return { server, origin: `http://127.0.0.1:${server.address().port}` };
}

const send = (chat, write = () => {}, signal = AbortSignal.timeout(4000)) => chat.send('test', write, signal);
const inventory = JSON.stringify({ models: [{ name: 'demo' }] });
const token = (content, done = false) => JSON.stringify({ message: { content }, done }) + '\n';

test('approval, local routing and model checks precede network access', () => {
  assert.throws(() => session('ollama', 'demo'), /No request sent.*11434/);
  assert.throws(() => session('default', 'demo', undefined, true), /Choose/);
  assert.throws(() => session('ollama', 'demo:cloud', undefined, true), /Remote/);
  for (const host of ['localhost:1', '127.1:1', 'example.org:1', '127.0.0.1:1/path', '127.0.0.1:65536', 'user@127.0.0.1:1']) {
    assert.throws(() => session('ollama', 'demo', `http://${host}`, true), /loopback/);
  }
});

for (const provider of ['ollama', 'llama.cpp', 'lm-studio']) {
  test(`${provider}: streams before EOF, rechecks inventory, remembers and clears`, async t => {
    const ollama = provider === 'ollama';
    const requests = [];
    let checks = 0;
    let finish;
    const { origin } = await fixture(t, (path, res, body) => {
      if (path === (ollama ? '/api/tags' : '/v1/models')) {
        checks++;
        return res.end(ollama ? inventory : '{"data":[{"id":"demo"}]}');
      }
      assert.equal(path, ollama ? '/api/chat' : '/v1/chat/completions');
      assert.equal(body.stream, true);
      assert.equal(body.model, 'demo');
      requests.push(body.messages);
      const frame = content => ollama ? token(content) : `data: ${JSON.stringify({ choices: [{ delta: { content } }] })}\r\n\r\n`;
      const data = Buffer.from(frame('☀\x1b'));
      const split = data.indexOf('☀') + 1;
      res.write(data.subarray(0, split));
      setImmediate(() => res.write(data.subarray(split)));
      finish = () => res.end(frame('!') + (ollama ? token('', true) : 'data: [DONE]\n\n'));
    });
    const chat = session(provider, 'demo', origin, true);
    for (let i = 0; i < 3; i++) {
      if (i === 2) chat.clear();
      const chunks = [];
      await send(chat, value => {
        chunks.push(value);
        if (chunks.length === 1) finish();
      });
      assert.deepEqual(chunks, ['☀', '!']);
    }
    assert.equal(checks, 3);
    assert.deepEqual(requests.map(messages => messages.length), [1, 3, 1]);
    assert.deepEqual(requests[1][1], { role: 'assistant', content: '☀!' });
  });
}

test('missing, remote, redirected and unreachable services never get prompts', async t => {
  let mode = 0;
  const { origin, server } = await fixture(t, (path, res) => {
    assert.equal(path, '/api/tags');
    if (++mode === 1) return res.end('{"models":[]}');
    if (mode === 2) return res.end('{"models":[{"name":"demo","remote_host":"remote"}]}');
    res.writeHead(307, { Location: origin + '/redirect' }).end();
  });
  const chat = session('ollama', 'demo', origin, true);
  for (const expected of [/Model missing/, /Remote/, /HTTP 307/]) await assert.rejects(send(chat), expected);
  await new Promise(resolve => server.close(resolve));
  await assert.rejects(send(chat), /Service unavailable/);
});

test('cancel and truncated replies discard partial turns; next message works', async t => {
  let attempt = 0;
  const { origin } = await fixture(t, (path, res, body) => {
    if (!body) return res.end(inventory);
    assert.equal(body.messages.length, 1);
    if (++attempt === 1) return res.write(token('partial'));
    res.end(token('answer', attempt === 3));
  });
  const chat = session('ollama', 'demo', origin, true);
  const cancel = new AbortController();
  await assert.rejects(send(chat, () => cancel.abort(), cancel.signal), /Cancelled/);
  await assert.rejects(send(chat), /incomplete/);
  await send(chat);
});

test('overlapping sends reject before inventory and cannot replace the first turn', async t => {
  const requests = [];
  let checks = 0;
  const { origin } = await fixture(t, (path, res, body) => {
    if (!body) {
      checks++;
      return res.end(inventory);
    }
    requests.push(body.messages);
    res.end(token('answer', true));
  });
  const chat = session('ollama', 'demo', origin, true);
  const first = send(chat);
  const second = chat.send('overlap', () => {}, AbortSignal.timeout(4000));
  await Promise.all([first, assert.rejects(second, /in progress/)]);
  assert.equal(checks, 1);
  await send(chat);
  assert.deepEqual(requests[1].map(m => m.content), ['test', 'answer', 'test']);
});

test('clear invalidates buffered frames and captured history even during the final write', async t => {
  const requests = [];
  const { origin } = await fixture(t, (path, res, body) => {
    if (!body) return res.end(inventory);
    requests.push(body.messages);
    res.end(requests.length === 2 ? token('partial') + token('late', true) : token('answer', true));
  });
  const chat = session('ollama', 'demo', origin, true);
  await send(chat);
  const chunks = [];
  const interrupted = send(chat, chunk => {
    chunks.push(chunk);
    if (chunk === 'partial') queueMicrotask(() => chat.clear());
  });
  const result = await Promise.allSettled([interrupted]);
  await send(chat);
  assert.deepEqual(requests.map(messages => messages.length), [1, 3, 1]);
  assert.deepEqual(chunks, ['partial']);
  assert.match(result[0].reason.message, /cleared/);
  await assert.rejects(send(chat, () => chat.clear()), /cleared/);
  await send(chat);
  assert.equal(requests.at(-1).length, 1);
});

test('terminal: cancel in flight, recover, clear and quit', { timeout: 6000 }, async t => {
  let attempt = 0;
  const { origin } = await fixture(t, (path, res, body) => {
    if (!body) return res.end(inventory);
    if (++attempt === 1) return res.write(token('first'));
    if (attempt === 2) return res.write(token('partial'));
    res.end(token('second', true));
  });
  const child = spawn(process.execPath, [fileURLToPath(new URL('console.mjs', import.meta.url)), 'ollama', 'demo', origin, '--approve-local']);
  t.after(() => child.kill());
  let output = '';
  let errors = '';
  child.stderr.on('data', data => { errors += data; });
  const commands = [
    ['You > ', 'one'], ['first', '/cancel'], ['You > ', 'two'], ['partial', '/clear'],
    ['You > ', 'three'], ['second\nYou > ', '/clear'], ['Context cleared.', '/quit'],
  ];
  child.stdout.on('data', data => {
    output += data;
    if (commands.length && output.includes(commands[0][0])) {
      child.stdin.write(commands.shift()[1] + '\n');
      output = '';
    }
  });
  assert.deepEqual(await once(child, 'close'), [0, null]);
  assert.match(errors, /Cancelled/);
  assert.match(errors, /Context cleared/);
  assert.equal(commands.length, 0);
});
