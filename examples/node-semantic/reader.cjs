'use strict';

// The trusted host owns both state snapshots. Never ask a renderer or a model
// which records the user may read. Inputs are plain, already parsed JSON.
const record = x => x !== null && typeof x === 'object' && !Array.isArray(x);
const text = (x, limit) => typeof x === 'string' && x.length <= limit && x.trim().length > 0;
const has = (x, key) => Object.prototype.hasOwnProperty.call(x, key);
const fields = (x, names) => record(x) && names.every(k => has(x,k) && text(x[k],256));
const current = s => fields(s,['active','account','index']) && has(s,'cancelled') &&
  s.cancelled === false && has(s,'allowed') && record(s.allowed);

// Capture authorized strings before dispatch. Drop the returned function when
// the request ends. It must not be cached across requests or account changes.
function beginCitation(state) {
  if (!current(state)) throw new TypeError('Expected an active authorized request');
  const { active, account, index } = state;
  const passages = new Map();
  for (const key of Object.keys(state.allowed)) {
    const passage = state.allowed[key];
    if (passages.size >= 256 || !text(key,256) || !text(passage,4096)) {
      throw new RangeError('Invalid or oversized passage set');
    }
    passages.set(key,passage);
  }
  return function forDisplay(reply, live) {
    if (!current(live) || live.active !== active || live.account !== account || live.index !== index ||
        !fields(reply,['id','index','source']) || reply.id !== active || reply.index !== index ||
        !has(reply,'quote') || !text(reply.quote,4096)) return null;
    const { source, quote } = reply;
    const passage = passages.get(source);
    if (!passage || !has(live.allowed,source) || live.allowed[source] !== passage ||
        !passage.includes(quote)) return null;
    // An exact substring can reverse a decision by omitting a negation. Display
    // the whole approved passage, never a generated answer or an isolated quote.
    return { source, passage };
  };
}

module.exports = { beginCitation };
