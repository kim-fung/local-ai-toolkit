'use strict';
const { beginCitation } = require('./reader.cjs');
const { records, citedField } = require('./search.cjs');

/** @typedef {{source:'EV-105', field:'location'} | {source:'PR-104', field:'instructions'}} FieldChoice */

// Trusted host only. Bind one request before dispatch, not when a reply arrives.
async function review(service, id, state) {
  const display = beginCitation(state);
  const { active, index } = state;
  const hit = await service.search(id);
  // Retain only a validated index into our immutable public snapshot.
  const position = hit?.status === 'ok' && hit.mode === 'hybrid' && [0, 1].includes(hit.index)
    ? hit.index : null;

  /**
   * @param {Parameters<typeof beginCitation>[0]} live Current host authorization
   * @param {FieldChoice} [choice] Explicit selection on this candidate, never inferred
   */
  return function present(live, choice) {
    if (position === null) return { status: hit?.status === 'cancelled' || hit?.status === 'unavailable'
      ? hit.status : 'abstain' };
    const passage = records[position];
    const source = passage.split('.')[0];
    const context = display({ id: active, index, source, quote: passage }, live);
    if (!context) return { status: 'abstain' };
    if (choice === undefined) return { status: 'candidate', ...context, revision: index };
    if (!choice || typeof choice !== 'object' || Array.isArray(choice) || Object.keys(choice).length !== 2 ||
        !Object.prototype.hasOwnProperty.call(choice, 'source') || choice.source !== source ||
        !Object.prototype.hasOwnProperty.call(choice, 'field')) return { status: 'abstain' };
    const fact = citedField({ status: 'ok', mode: 'hybrid', index: position }, choice.field);
    if (!fact || fact.key !== source) return { status: 'abstain' };
    return { status: 'confirmed-field', ...context, revision: index,
      field: fact.field, quote: fact.quote, start: fact.start };
  };
}

module.exports = { review };
