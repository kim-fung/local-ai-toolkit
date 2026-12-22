// Lowercasing alone chooses ς or σ according to surrounding letters.
function fold(text) {
  return text.toLowerCase().replaceAll('ς', 'σ');
}

function yieldTurn() {
  return new Promise(resolve => setImmediate(resolve));
}

/** Return {index, quote} or null. Local provider(query, frozenPassages, signal) selects a zero-based index or null. */
export async function cite(query, passages, { provider, signal } = {}) {
  signal?.throwIfAborted();
  if (typeof query !== 'string' || !query.trim()) throw new TypeError('Expected a nonblank query');
  if (!Array.isArray(passages)) throw new TypeError('Expected an array of authorized passages');
  if (provider !== undefined && typeof provider !== 'function') throw new TypeError('Expected a provider function');
  // Capture the whole snapshot before yielding so queued edits cannot change it.
  const snapshot = new Array(passages.length);
  for (let i = 0; i < snapshot.length; i++) {
    signal?.throwIfAborted();
    snapshot[i] = passages[i];
  }
  Object.freeze(snapshot);
  for (const [i, passage] of snapshot.entries()) {
    if (signal && i && i % 256 === 0) await yieldTurn();
    signal?.throwIfAborted();
    if (typeof passage !== 'string' || !passage.trim()) throw new TypeError('Expected nonblank passages');
  }
  signal?.throwIfAborted();
  if (!snapshot.length) return null;
  if (provider !== undefined) {
    const index = await provider(query, snapshot, signal);
    signal?.throwIfAborted();
    if (index === null) return null;
    if (!Number.isInteger(index) || index < 0 || index >= snapshot.length) throw new RangeError('Invalid citation index');
    return { index, quote: snapshot[index] };
  }
  const terms = fold(query.trim()).split(/\s+/);
  for (const [index, quote] of snapshot.entries()) {
    if (signal && index && index % 256 === 0) await yieldTurn();
    signal?.throwIfAborted();
    const lower = fold(quote);
    if (terms.every(term => lower.includes(term))) return { index, quote };
  }
  return null;
}
