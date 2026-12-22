// Return a zero-based index into an authorized, immutable snapshot or null.
// Use the same approved local encoder for the entire request. No implicit retries.
export async function find(query, passages, { encode, minimum, signal } = {}) {
  signal?.throwIfAborted();
  const text = query.trim();
  if (!text || !passages.length) return null;
  if (encode === undefined) {
    if (minimum !== undefined) throw new TypeError('A similarity threshold requires an encoder');
    const terms = text.toLowerCase().split(/\s+/);
    const hit = passages.findIndex(line => terms.every(t => line.toLowerCase().includes(t)));
    return hit < 0 ? null : hit;
  }
  if (!Number.isFinite(minimum) || minimum < -1 || minimum > 1) throw new RangeError('Invalid minimum');
  const q = unit(await encode(text, signal));
  let best = null, floor = minimum;
  for (let i = 0; i < passages.length; i++) {
    signal?.throwIfAborted();
    const v = unit(await encode(passages[i], signal));
    signal?.throwIfAborted();
    if (q.length !== v.length) throw new RangeError('Embedding widths differ');
    const score = q.reduce((sum, x, j) => sum + x * v[j], 0);
    if (best === null ? score >= floor - 1e-12 : score > floor + 1e-12) { best = i; floor = score; }
  }
  return best;
}

function unit(vector) {
  if (!Array.isArray(vector) && !(vector instanceof Float32Array) && !(vector instanceof Float64Array)) {
    throw new TypeError('Expected numeric components');
  }
  const values = Array.from(vector);
  if (!values.every(Number.isFinite)) throw new RangeError('Invalid vector');
  const length = Math.sqrt(values.reduce((sum, x) => sum + x * x, 0));
  if (!Number.isFinite(length) || length === 0) throw new RangeError('Invalid vector');
  return values.map(x => x / length);
}
