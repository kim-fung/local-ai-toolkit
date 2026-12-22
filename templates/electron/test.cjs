const assert = require('node:assert/strict');
const { answer, goal, example } = require('./desk.cjs');

async function test() {
  assert.match(await answer(goal, example), /Printing is on level two/);
  assert.match(await answer('chat', 'hello'), /Hello!/);
  for (const [query, expected] of [
    ['box', 'Returns go in the blue box.'], ['two', 'Printing is on level two.'],
    ['  OX\t BLu  ', 'Returns go in the blue box.']
  ]) assert.equal(await answer('search', query), `Sample (no inference): ${expected}`);
  assert.match(await answer('search', 'returns printing'), /No match/);
  await assert.rejects(answer('search', '  '), /single line/);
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
  for (const id of [undefined, '', 'fixture:cloud', 'x-remote:1', 'x:REMOTE', 'https://example.invalid']) {
    const result = await answer('chat', 'printing', id, simulated);
    assert.equal(calls, 0, `Unexpected generation for ${id}`);
    assert.match(result, id === undefined ? /Sample \(no inference\)/ : /unavailable.*Printing/);
  }
  const misleading = async () => { calls++; return 'Printing is in the basement.'; };
  for (const query of ['printing', 'parking', 'returns printing', 'is']) {
    const expected = await answer('search', query);
    for (const model of ['fixture:1', '']) {
      assert.equal(await answer('search', query, model, misleading),
        `Local inference unavailable for search. No query sent. ${expected}`);
    }
  }
  assert.equal(calls, 0);
  assert.match(await answer('chat', 'printing', 'fixture:1', simulated), /Test reply/);
  assert.equal(calls, 1);
  for (const fail of [async () => { throw Error(); }, async () => ' ']) {
    assert.match(await answer('chat', 'printing', 'fixture:1', fail), /unavailable.*Printing/);
  }
  console.log(`PASS: ${goal} example, chat, search, input checks and simulated adapter recovery (Node only).`);
}
test().catch(error => { console.error(error); process.exitCode = 1; });
