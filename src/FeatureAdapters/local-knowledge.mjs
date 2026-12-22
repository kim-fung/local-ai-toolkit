/** Return {index, quote} or null. Local provider(query, frozenPassages, signal) selects a zero-based index or null. */
export async function cite(query, passages, { provider, signal } = {}) {
  signal?.throwIfAborted();
  if (typeof query !== 'string' || !query.trim()) throw new TypeError('Expected a nonblank query');
  if (!Array.isArray(passages)) throw new TypeError('Expected an array of authorized passages');
  const snapshot = Object.freeze([...passages]);
  if (snapshot.some(p => typeof p !== 'string' || !p.trim())) throw new TypeError('Expected nonblank passages');
  if (provider !== undefined && typeof provider !== 'function') throw new TypeError('Expected a provider function');
  if (!snapshot.length) return null;
  if (provider !== undefined) {
    const index = await provider(query, snapshot, signal);
    signal?.throwIfAborted();
    if (index === null) return null;
    if (!Number.isInteger(index) || index < 0 || index >= snapshot.length) throw new RangeError('Invalid citation index');
    return { index, quote: snapshot[index] };
  }
  const terms = query.trim().toLowerCase().split(/\s+/);
  for (const [index, quote] of snapshot.entries()) {
    signal?.throwIfAborted();
    const lower = quote.toLowerCase();
    if (terms.every(term => lower.includes(term))) return { index, quote };
  }
  return null;
}
