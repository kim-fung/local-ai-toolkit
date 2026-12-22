/** Unique case-sensitive 'field: value' or async local provider(source, field, signal). Returns verbatim text or null. */
export async function extract(source, field, { provider, signal } = {}) {
  signal?.throwIfAborted();
  if (typeof source !== 'string' || !source.trim()) throw new TypeError('Expected nonblank source text');
  if (typeof field !== 'string' || !field || field.trim() !== field || /[:\r\n]/.test(field)) {
    throw new TypeError('Expected a trimmed single-line label without colon');
  }
  if (provider !== undefined) {
    if (typeof provider !== 'function') throw new TypeError('Expected a provider function');
    const value = await provider(source, field, signal);
    signal?.throwIfAborted();
    if (value === null) return null;
    if (typeof value !== 'string' || !value.trim() || !source.includes(value)) throw new TypeError('Expected a nonblank verbatim value');
    return value;
  }
  let result = null;
  for (const [line] of source.matchAll(/[^\r\n]+/g)) {
    signal?.throwIfAborted();
    const colon = line.indexOf(':');
    if (colon < 0 || line.slice(0, colon).trim() !== field) continue;
    if (result !== null) return null;
    result = line.slice(colon + 1).trim();
  }
  return result || null;
}
