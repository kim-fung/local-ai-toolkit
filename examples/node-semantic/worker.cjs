'use strict';
const { spawn } = require('node:child_process');
const { join } = require('node:path');
const { probes, passages, validateSession } = require('./search.cjs');

function encodeBatch(session, texts, signal) {
  signal.throwIfAborted();
  return new Promise((resolve, reject) => {
    const host = join(process.env.ProgramFiles, 'dotnet', 'dotnet.exe');
    const dir = join(process.env.TEMP, 'windows-local-ai', `node-semantic-${session}`);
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
process.once('message', async ({ id, session }) => {
  process.once('message', () => controller.abort());
  const { signal } = controller;
  try {
    validateSession(session);
    if (!Number.isInteger(id) || !probes[id]) throw new Error('Invalid fixture');
    const { find } = await import('../../src/SearchAdapter/local-search.mjs');
    const query = probes[id];
    const options = { signal };
    if (session !== undefined) {
      options.encode = await encodeBatch(session, [query, ...passages], signal);
      options.minimum = 0.45; // Fixture policy only; see README for calibration.
    }
    const index = await find(query, passages, options);
    signal.throwIfAborted();
    process.send({ mode: options.encode ? 'semantic' : 'lexical', index });
  } catch { process.exitCode = 2; }
  finally { if (process.connected) process.disconnect(); }
});
