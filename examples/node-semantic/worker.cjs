'use strict';
const { spawn } = require('node:child_process');
const { join } = require('node:path');
const { probes, passages, questions, lookupQuestions, records, hybrid, validateSession } = require('./search.cjs');

function encodeBatch(session, texts, signal) {
  signal.throwIfAborted();
  return new Promise((resolve, reject) => {
    const host = join(process.env.ProgramFiles, 'dotnet', 'dotnet.exe');
    const dir = join(process.env.TEMP, 'local-ai-toolkit', `node-semantic-${session}`);
    const child = spawn(host, [join(dir, 'Local.dll'), 'batch'], {
      cwd: dir, windowsHide: true, stdio: ['pipe', 'pipe', 'ignore']
    });
    let raw = '', failed = false;
    function stop() {
      if (failed) return;
      failed = true;
      child.kill('SIGKILL');
    }
    const timer = setTimeout(stop, 20000);
    signal.addEventListener('abort', stop, { once: true });
    child.on('error', stop);
    child.stdin.on('error', stop);
    child.stdout.on('error', stop);
    child.stdout.on('data', chunk => {
      if (raw.length + chunk.length > 32768) stop();
      else raw += chunk.toString('ascii');
    });
    child.once('close', code => {
      clearTimeout(timer);
      signal.removeEventListener('abort', stop);
      try {
        if (failed || code !== 0) throw new Error();
        const rows = JSON.parse(raw);
        if (!Array.isArray(rows) || rows.length !== texts.length ||
            !rows.every(row => Array.isArray(row) && row.length === 384 && row.every(Number.isFinite))) {
          throw new Error();
        }
        const vectors = new Map(texts.map((text, i) => [text, rows[i]]));
        resolve(text => vectors.get(text));
      } catch { reject(new Error('Encoder unavailable')); }
    });
    child.stdin.end(JSON.stringify(texts));
  });
}

const controller = new AbortController();
process.once('disconnect', () => controller.abort());
process.once('message', async ({ id, session, catalogue, lookup }) => {
  process.once('message', () => controller.abort());
  const { signal } = controller;
  try {
    validateSession(session);
    if (catalogue !== undefined && (!session || !['semantic', 'hybrid'].includes(catalogue))) throw new Error('Invalid catalogue');
    if (lookup !== undefined && (![true, 'intent'].includes(lookup) || catalogue !== 'hybrid')) throw new Error('Invalid lookup');
    const fixtures = lookup === 'intent' ? require('./intent-cases.cjs') : lookup ? lookupQuestions : catalogue ? questions : probes;
    const query = fixtures[id];
    const snapshot = catalogue ? records : passages;
    if (!Number.isInteger(id) || !query) throw new Error('Invalid fixture');
    const { find } = await import('../../src/SearchAdapter/local-search.mjs');
    const options = { signal };
    if (session !== undefined) {
      // find requests the query first. Keep the fixed three-vector batch even
      // for a constrained topic, but avoid starting MiniLM for key-only decisions.
      let batch;
      options.encode = async text => {
        batch ??= await encodeBatch(session, [text, ...snapshot], signal);
        return batch(text);
      };
      options.minimum = 0.45; // Fixture policy only; see README for calibration.
    }
    let index;
    if (catalogue) {
      // Keep the paired ranking comparison independent of the reader example.
      index = catalogue === 'hybrid' ? await hybrid(find, query, snapshot, options)
        : await find(query, snapshot, options);
    } else {
      const { search } = await import('../../src/javascript/search.mjs');
      // Only public, fixed fixtures run in this disposable one-request worker.
      const state = { requestId: `fixture-${id}`, account: 'demo', revision: '1',
        passages: snapshot.map((text, i) => ({ id: String(i), text })) };
      const hit = await search(query, state, () => state, options);
      index = hit === null ? null : Number(hit.id);
    }
    signal.throwIfAborted();
    process.send({ mode: catalogue ?? (options.encode ? 'semantic' : 'lexical'), index });
  } catch { process.exitCode = 2; }
  finally { if (process.connected) process.disconnect(); }
});
