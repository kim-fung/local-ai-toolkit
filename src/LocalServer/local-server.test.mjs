import assert from 'node:assert/strict';
import { spawn } from 'node:child_process';
import { once } from 'node:events';
import { fileURLToPath } from 'node:url';
import { after, before, test } from 'node:test';
import { ask, listModels } from './local-server.mjs';

let fake;
let port;
before(async () => {
  fake = spawn(process.execPath, [fileURLToPath(new URL('./fake-server.mjs', import.meta.url))]);
  port = Number(String((await once(fake.stdout, 'data'))[0]));
});
after(() => fake.kill());

test('lists models and returns a reply', async () => {
  assert.ok((await listModels(port)).includes('good'));
  assert.equal(await ask(port, 'pair', 'hi'), 'any version');
  assert.equal(await ask(port, 'good', 'Café?'), '1 user false: Café?');
});

test('rejects replies that cannot be trusted', async () => {
  for (const model of ['cut', 'empty', 'odd', 'broken', 'moved', 'fails', 'swapped', 'pair@q4_k_m', 'huge']) await assert.rejects(ask(port, model, 'hi'), undefined, model);
  assert.deepEqual(await (await fetch(`http://127.0.0.1:${port}/hits`)).json(), { hits: 0 });
});

test('says when Ollama probably dropped the start of the text', async () => {
  await assert.rejects(ask(port, 'dropped', 'hi'), /4096 tokens/);
  await assert.rejects(ask(port, 'dropped-small', 'hi'), /1024 tokens/);
  assert.equal(await ask(port, 'fits', 'hi'), 'from all of it');
  for (const model of ['unlisted', 'other-app']) assert.equal(await ask(port, model, 'hi'), 'not checked');
});

test('says when the text is too long', async () => {
  await assert.rejects(ask(port, 'long-ollama', 'hi'), /limit of 1024 tokens/);
  await assert.rejects(ask(port, 'long-lm', 'hi'), /limit of 32768 tokens/);
});

test('says what an empty error was', () => assert.rejects(ask(port, 'empty-error', 'hi'), /answered 304/));

test('refuses bad input before sending it', async () => {
  for (const bad of [0, 70000, '1234', 'example.com']) await assert.rejects(listModels(bad), RangeError);
  await assert.rejects(ask(port, 'big:120b-cloud', 'hi'), /online/);
  await assert.rejects(ask(port, 'unknown', 'hi'), /does not list/);
  await assert.rejects(ask(port, 'good', ' '), TypeError);
});

test('can be cancelled', async () => {
  await assert.rejects(ask(port, 'slow', 'hi', { signal: AbortSignal.timeout(300) }), { name: 'TimeoutError' });
  await assert.rejects(ask(port, 'slow', 'hi', { signal: AbortSignal.abort() }), { name: 'AbortError' });
});

test('stops waiting on its own', async () => {
  await assert.rejects(ask(port, 'slow', 'hi', { timeoutMs: 300 }), { name: 'TimeoutError' });
  await assert.rejects(ask(port, 'good', 'hi', { timeoutMs: 0 }), RangeError);
});
