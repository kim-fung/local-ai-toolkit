import assert from 'node:assert/strict';

async function exercise(call, valid, invalid) {
  const stop = new AbortController();
  await assert.rejects(call({ signal: AbortSignal.abort(), provider: assert.fail }), { name: 'AbortError' });
  await assert.rejects(call({ provider: async () => invalid }), /Expected|exceeds|Invalid/);
  await assert.rejects(call({ provider: async () => { throw new Error('offline'); } }), /offline/);
  await assert.rejects(call({ signal: stop.signal, provider: async (...args) => {
    assert.equal(args.at(-1), stop.signal);
    await Promise.resolve();
    stop.abort();
    return valid;
  } }), { name: 'AbortError' });
}

const tests = {
  async chat({ reply }) {
    assert.equal(await reply('Hi', { manual: ' OK ' }), ' OK ');
    assert.equal(await reply('Hi', { provider: async p => p + '!' }), 'Hi!');
    await assert.rejects(reply('Hi'), TypeError);
    await assert.rejects(reply('Hi', { manual: 'Both', provider: assert.fail }), TypeError);
    await exercise(opts => reply('Hi', opts), 'OK', ' ');
  },
  async ocr({ read }) {
    const bytes = Uint8Array.of(42);
    assert.equal(await read(bytes, { manual: 'A\nB' }), 'A\nB');
    assert.equal(await read(bytes, { provider: async b => String(b[0]) }), '42');
    await assert.rejects(read(new Uint8Array(), { manual: 'A' }), TypeError);
    await assert.rejects(read(bytes), TypeError);
    await exercise(opts => read(bytes, opts), 'A', '');
  },
  async summarize({ summarize }) {
    assert.equal(await summarize(' A \r\n\n B\rC', { maxLines: 2 }), 'A\nB');
    assert.equal(await summarize('A', { maxLines: 1, provider: async (s, n) => s + n }), 'A1');
    await assert.rejects(summarize('A', { maxLines: 0 }), RangeError);
    await exercise(opts => summarize('A', { ...opts, maxLines: 1 }), 'A', 'A\nB');
  },
  async knowledge({ cite }) {
    const rows = ['Blue', 'Blue sky'];
    const hit = { index: 1, quote: 'Blue sky' };
    assert.deepEqual(await cite('SKY blue', rows), hit);
    for (const term of ['ΟΣ', 'ος', 'οσ']) {
      assert.deepEqual(await cite(term, ['ΟΣΑ']), { index: 0, quote: 'ΟΣΑ' });
    }
    const stop = new AbortController();
    const duringCopy = ['x'];
    Object.defineProperty(duringCopy, 0, { get() { stop.abort(); return 'x'; } });
    await assert.rejects(cite('x', duringCopy, { signal: stop.signal, provider: assert.fail }), { name: 'AbortError' });
    const queued = new AbortController();
    setImmediate(() => queued.abort());
    await assert.rejects(cite('x', Array(4096).fill('x'), { signal: queued.signal, provider: assert.fail }), { name: 'AbortError' });
    assert.equal(await cite('rain', rows), null);
    assert.deepEqual(await cite('sky', rows, { provider: async (q, p) => {
      rows[1] = 'Changed';
      assert.equal(q, 'sky');
      assert.equal(p[1], 'Blue sky');
      return 1;
    } }), hit);
    await assert.rejects(cite('x', [' ']), TypeError);
    await exercise(opts => cite('x', rows, opts), 0, 2);
  },
  async extraction({ extract }) {
    assert.equal(await extract('Other: 0\r\nTime: 10:20', 'Time'), '10:20');
    assert.equal(await extract('A: 1\nA: 2', 'A'), null);
    assert.equal(await extract('A: 1', 'a'), null);
    assert.equal(await extract('ID 07', 'ID', { provider: async (s, k) => s.slice(k.length + 1) }), '07');
    await assert.rejects(extract('ID 07', 'ID:'), TypeError);
    await exercise(opts => extract('ID 07', 'ID', opts), '07', '08');
  },
};

for (const name of process.argv.length > 2 ? process.argv.slice(2) : Object.keys(tests)) {
  if (!Object.hasOwn(tests, name)) throw new Error('Unknown fixture');
  await tests[name](await import(`../local-${name}.mjs`));
}
