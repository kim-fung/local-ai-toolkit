'use strict';

const fs = require('node:fs');
const { tmpdir } = require('node:os');
const { join } = require('node:path');

function features(text, version) {
  if (version !== 1 && version !== 2) throw new Error('Unsupported index version');
  const counts = Object.create(null);
  for (const term of text.toLowerCase().match(/[a-z0-9]+/g) ?? []) {
    counts[term] = version === 1 ? 1 : (counts[term] ?? 0) + 1;
  }
  return counts;
}

function norm(vector) {
  return Math.hypot(...Object.values(vector));
}

function search(index, current, reader, query) {
  const terms = features(query, index.version);
  return rank(index.rows, current, reader, terms);
}

function rank(rows, current, reader, terms) {
  const length = norm(terms);
  if (!length) throw new Error('Expected a query with ASCII letters or digits');
  const hits = [];
  for (const { id, revision, vector } of rows) {
    const doc = current.get(id);
    if (!doc || doc.revision !== revision || !Array.isArray(doc.readers) || !doc.readers.includes(reader)) continue;
    let dot = 0;
    for (const [term, count] of Object.entries(vector)) dot += count * (terms[term] ?? 0);
    if (dot > 0) hits.push({ id, score: dot / (length * norm(vector)), text: doc.text });
  }
  return hits.sort((a, b) => b.score - a.score || (a.id < b.id ? -1 : 1));
}

function lexicalIndex(current, version) {
  const rows = Array.from(current, ([id, doc]) => ({
    id, revision: doc.revision, vector: features(doc.text, version)
  }));
  return { version, rows };
}

function persist(directory, current, version) {
  const path = join(directory, `index-v${version}.json`);
  fs.writeFileSync(path, JSON.stringify(lexicalIndex(current, version)), { flag: 'wx' });
  return () => {
    const index = JSON.parse(fs.readFileSync(path, 'utf8'));
    if (index.version !== version || !Array.isArray(index.rows)) throw new Error('Incompatible snapshot');
    return index;
  };
}

function document(text, revision = 1) {
  return { text, revision, readers: ['guest', 'crew'] };
}

function* stages(reader = 'guest', query = 'solar panel') {
  if (!['guest', 'crew'].includes(reader)) throw new Error('Expected guest or crew');
  const current = new Map([
    ['manual', document('Solar panel alignment')],
    ['log', document('Solar panel inspection log')],
    ['memo', document('Solar sail memo')],
    ['plan', document('Solar farm plan')],
    ['menu', document('Lunch menu')]
  ]);
  const directory = fs.mkdtempSync(join(tmpdir(), 'local-search-'));
  try {
    const run = load => search(load(), current, reader, query);
    const original = persist(directory, current, 1);
    yield ['baseline', run(original)];

    current.set('plan', document('Solar battery storage', 2));
    current.set('guide', document('Solar panel guide: panel care'));
    const updated = persist(directory, current, 2);

    // Both snapshots still contain these rows. Permissions live outside them.
    current.delete('log');
    current.get('memo').readers = ['crew'];
    yield ['updated', run(updated)];
    yield ['rollback', run(original)];
  } finally {
    fs.rmSync(directory, { recursive: true, force: true });
  }
}

module.exports = { search, stages, rank, features, document, lexicalIndex };

if (require.main === module) {
  const [reader, ...words] = process.argv.slice(2);
  try {
    for (const [stage, hits] of stages(reader, words.length ? words.join(' ') : undefined)) {
      console.log(JSON.stringify({ stage, hits }));
    }
  } catch {
    console.error('Search failed. Check temporary storage and usage: node search.cjs [guest|crew] [synthetic query]');
    process.exitCode = 1;
  }
}
