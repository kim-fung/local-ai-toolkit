'use strict';
const assert = require('node:assert/strict');
const { search, stages } = require('./search.cjs');
const demo = (...args) => Object.fromEntries(stages(...args));

const current = new Map([
  ['a', { revision: 1, readers: ['guest'], text: 'solar' }],
  ['b', { revision: 1, readers: ['guest'], text: 'solar sail' }]
]);
const index = { version: 1, rows: [
  { id: 'b', revision: 1, vector: { solar: 1, sail: 1 } },
  { id: 'a', revision: 1, vector: { solar: 1 } }
] };
assert.deepEqual(search(index, current, 'guest', 'Solar!').map(hit => hit.id), ['a', 'b']);
// The single-term document stays fixed; the query changes from (1, 1) to (2, 1).
for (const [version, expected] of [[1, 1 / Math.sqrt(2)], [2, 2 / Math.sqrt(5)]]) {
  const hits = search({ ...index, version }, current, 'guest', 'solar solar sail');
  assert.ok(Math.abs(hits.find(hit => hit.id === 'a').score - expected) < 1e-12);
}
assert.deepEqual(search(index, current, 'guest', 'sunlight'), []);
assert.deepEqual(search(index, current, 'guest', 'constructor'), []);
assert.throws(() => search({ ...index, version: 3 }, current, 'guest', 'solar'), /Unsupported/);
assert.throws(() => demo('guest', '!!!'), /ASCII/);
assert.throws(() => demo('admin'), /guest or crew/);
current.get('a').readers = undefined;
current.delete('b');
assert.deepEqual(search(index, current, 'guest', 'solar'), []);

const ids = hits => hits.map(hit => hit.id);
const guest = demo();
assert.deepEqual(ids(guest.baseline), ['manual', 'log', 'memo', 'plan']);
assert.deepEqual(ids(guest.updated), ['manual', 'guide', 'plan']);
assert.deepEqual(ids(guest.rollback), ['manual']);
assert.deepEqual(guest, demo());
assert.deepEqual(ids(demo('crew', 'solar').rollback), ['manual', 'memo']);
assert.deepEqual(ids(demo('crew', 'battery').updated), ['plan']);
assert.deepEqual(demo('crew', 'farm').rollback, []);
assert.deepEqual(demo('guest', 'inspection').updated, []);
assert.deepEqual(demo('guest', 'memo').updated, []);
assert.deepEqual(ids(demo('crew', 'memo').updated), ['memo']);
assert.ok(Math.abs(demo('guest', 'panel').updated[0].score - 2 / Math.sqrt(7)) < 1e-12);
console.log('Local search checks passed.');
