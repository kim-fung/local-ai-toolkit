const assert = require('node:assert/strict');
const { answer, goal, example } = require('./desk.cjs');

async function test() {
  assert.match(await answer(goal, example), /Printing is on level two/);
  assert.match(await answer('chat', 'hello'), /Hello!/);
  assert.match(await answer('search', 'returns printing'), /blue box\.\nPrinting/);
  assert.match(await answer('search', 'parking'), /No match/);
  for (const value of [null, {}, '  ', 'a\nb', 'x'.repeat(241)]) {
    await assert.rejects(answer('chat', value), /single line/);
  }
  let calls = 0;
  const simulated = async (prompt, model) => {
    calls++;
    assert.equal(model, 'fixture:1');
    assert.match(prompt, /Question: printing/);
    return 'Test reply';
  };
  for (const id of [undefined, '', 'fixture:cloud', 'https://example.invalid']) {
    await answer('chat', 'printing', id, simulated);
  }
  assert.equal(calls, 0);
  assert.match(await answer('search', 'printing', 'fixture:1', simulated), /Test reply/);
  assert.equal(calls, 1);
  for (const fail of [async () => { throw Error(); }, async () => ' ']) {
    assert.match(await answer('chat', 'printing', 'fixture:1', fail), /unavailable.*Printing/);
  }
  console.log(`PASS: ${goal} example, chat, search, input checks and simulated adapter recovery (Node only).`);
}
test().catch(error => { console.error(error); process.exitCode = 1; });
