'use strict';

const { features, rank, document, search, lexicalIndex } = require('./search.cjs');

// Training examples are labelled contexts, never retrieval documents or queries.
const contexts = [
  ['motor', 'car highway'], ['motor', 'auto sedan'],
  ['pedal', 'bike trail'], ['pedal', 'cycle helmet'],
  ['service', 'repair workshop'], ['service', 'maintenance tools'],
  ['space', 'parking garage'], ['space', 'permit lot']
];

function fit(samples) {
  const associations = new Map();
  for (const [label, text] of samples) {
    for (const term of Object.keys(features(text, 1))) {
      const counts = associations.get(term) ?? Object.create(null);
      counts[label] = (counts[label] ?? 0) + 1;
      associations.set(term, counts);
    }
  }
  function encode(text) {
    const vector = Object.create(null);
    for (const term of Object.keys(features(text, 1))) {
      for (const [label, count] of Object.entries(associations.get(term) ?? {})) {
        vector[label] = (vector[label] ?? 0) + count;
      }
    }
    return vector;
  }
  return { key: JSON.stringify(['association-v1', samples]), encode };
}

function modelKey(model) {
  const { key } = model;
  if (typeof key !== 'string' || !key.trim()) throw new Error('Model and index mismatch: invalid model key');
  return key;
}

function build(current, model) {
  return {
    key: modelKey(model),
    rows: Array.from(current, ([id, doc]) => ({
      id, revision: doc.revision, vector: model.encode(doc.text)
    }))
  };
}

function retrieve(index, model, current, reader, query) {
  if (index.key !== modelKey(model)) throw new Error('Model and index mismatch');
  const vector = model.encode(query);
  if (!Object.keys(vector).length) return [];
  return rank(index.rows, current, reader, vector);
}

function* compare(reader = 'guest', query = 'auto maintenance') {
  if (!['guest', 'crew'].includes(reader)) throw new Error('Expected guest or crew');
  const current = new Map([
    ['garage', document('Car repair')],
    ['rack', document('Bike repair')],
    ['lot', document('Car parking')]
  ]);
  const lexical = lexicalIndex(current, 1);
  const first = fit(contexts);
  const second = fit([...contexts, ['motor', 'automobile commute']]);
  const original = build(current, first);
  const updated = build(current, second);
  const run = (stage, index, model) => ({
    stage, lexical: search(lexical, current, reader, query),
    semantic: retrieve(index, model, current, reader, query)
  });
  yield run('baseline', original, first);
  current.delete('rack');
  current.get('garage').readers = ['crew'];
  yield run('updated', updated, second);
  yield run('rollback', original, first);
}

module.exports = { fit, build, retrieve, compare, contexts };

if (require.main === module) {
  const [reader, ...words] = process.argv.slice(2);
  try {
    for (const result of compare(reader, words.length ? words.join(' ') : undefined)) {
      console.log(JSON.stringify(result));
    }
  } catch {
    console.error('Search failed. Usage: node semantic.cjs [guest|crew] [synthetic query]');
    process.exitCode = 1;
  }
}
