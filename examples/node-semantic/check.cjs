'use strict';
const assert = require('node:assert/strict');
const { createSearch } = require('./search.cjs');

async function check() {
  const lexical = createSearch();
  if (process.argv.length === 2) {
    assert.throws(() => createSearch('../not-a-session'), /Invalid staging/);
    for (const bad of [-1, 3, 0.5, null, '0', { id: 0, path: 'x' }]) {
      await assert.rejects(lexical.search(bad), /Invalid fixture/);
    }
    const pending = lexical.search(0);
    lexical.cancel();
    assert.deepEqual(await pending, { status: 'cancelled' });

    // Simulate a job that completes successfully despite cancellation.
    const delayed = createSearch(undefined, async id => ({ status: 'ok', index: id }));
    const old = delayed.search(0);
    const newer = delayed.search(1);
    assert.deepEqual(await old, { status: 'cancelled' });
    assert.equal((await newer).index, 1);

    const broken = createSearch(undefined, async () => { throw new Error('private diagnostics'); });
    assert.deepEqual(await broken.search(0), { status: 'unavailable' });
    // Explicitly select lexical after failure, never silently lower the threshold.
    assert.deepEqual(await lexical.search(0), { status: 'ok', mode: 'lexical', index: 1 });
    assert.deepEqual(await lexical.search(1), { status: 'ok', mode: 'lexical', index: null });
    console.log('PASS guards: fixture IDs, cancel, stale reply, failure, lexical hit and miss (no model)');
    return;
  }
  assert.equal(process.argv.length, 4);
  assert.equal(process.argv[2], '--local');
  const local = createSearch(process.argv[3]);
  for (const [id, index] of [[1, 1], [2, null]]) {
    const result = await local.search(id);
    assert.deepEqual(result, { status: 'ok', mode: 'semantic', index });
    console.log(`PASS MiniLM CPU: fixture ${id} -> ${index ?? 'abstain'}`);
  }
}
// An unresolved Promise alone cannot keep Node alive. Fail closed on early exit.
process.exitCode = 1;
check().then(() => { process.exitCode = 0; }, error => console.error(error));
