'use strict';
const assert = require('node:assert/strict');
const { fit, build, retrieve, compare, contexts } = require('./semantic.cjs');

const tiny = fit([['a', 'red'], ['b', 'red'], ['b', 'blue']]);
assert.deepEqual({ ...tiny.encode('RED blue') }, { a: 1, b: 2 });
const wrong = fit([['a', 'blue'], ['b', 'red']]);
assert.throws(() => retrieve(build(new Map(), tiny), wrong, new Map(), 'guest', 'red'), /mismatch/);
const unkeyed = { encode: tiny.encode };
assert.throws(() => retrieve({ rows: [] }, tiny, new Map(), 'guest', 'red'), /mismatch/);
assert.throws(() => retrieve(build(new Map(), tiny), unkeyed, new Map(), 'guest', 'red'), /mismatch/);
assert.throws(() => retrieve({ rows: [] }, unkeyed, new Map(), 'guest', 'red'), /mismatch/);
for (const key of [undefined, null, '', '  ', 1, true, {}]) {
  const model = { ...tiny, key };
  assert.throws(() => retrieve({ rows: [], key }, model, new Map(), 'guest', 'red'), /mismatch/);
  assert.throws(() => build(new Map(), model), /mismatch/);
}

for (const [query, expected] of [['auto maintenance', 'garage'], ['cycle maintenance', 'rack']]) {
  assert.ok(contexts.every(([, text]) => !text.includes(query)));
  const [before] = compare('guest', query);
  assert.deepEqual(before.lexical, []);
  assert.equal(before.semantic[0].id, expected);
  assert.ok(Math.abs(before.semantic[0].score - 1) < 1e-12);
  assert.ok(before.semantic[1].score < before.semantic[0].score);
}

const ids = hits => hits.map(hit => hit.id);
for (const reader of ['guest', 'crew']) {
  const results = [...compare(reader, 'repair')];
  assert.deepEqual(results, [...compare(reader, 'repair')]);
  for (const path of ['lexical', 'semantic']) {
    assert.deepEqual(ids(results[0][path]), ['garage', 'rack']);
    for (const result of results.slice(1)) {
      assert.deepEqual(ids(result[path]), reader === 'crew' ? ['garage'] : []);
    }
  }
}
assert.deepEqual([...compare('crew', 'automobile')].map(r => ids(r.semantic)), [[], ['garage', 'lot'], []]);
assert.deepEqual([...compare('guest', 'ocean')][0].semantic, []);
// False positive: the unknown word "tune" cannot disambiguate the audio sense.
assert.deepEqual([...compare('guest', 'auto tune')][0].semantic.map(h => h.id), ['garage', 'lot']);
assert.throws(() => [...compare('admin')], /guest or crew/);
console.log('Association search checks passed.');
