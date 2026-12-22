/** Supply an approved async provider(text, signal) returning a number array or Float32Array. */
export async function embed(text, dimensions, { provider, signal } = {}) {
  signal?.throwIfAborted();
  if (typeof text !== 'string' || text.length > 8192 || !text.trim())
    throw new TypeError('Expected nonblank text of at most 8192 characters');
  if (!Number.isInteger(dimensions) || dimensions < 1 || dimensions > 8192)
    throw new TypeError('Expected 1–8192 dimensions');
  if (provider == null) return { supported: false, value: null };
  if (typeof provider !== 'function') throw new TypeError('Expected a provider function');

  const vector = await provider(text, signal);
  signal?.throwIfAborted();
  if (!(Array.isArray(vector) || vector instanceof Float32Array) || vector.length !== dimensions)
    throw new TypeError('Unexpected vector shape');
  const value = new Float32Array(dimensions);
  for (let i = 0; i < dimensions; i++) {
    const component = vector[i];
    if (!Number.isFinite(component) || !Number.isFinite(Math.fround(component)))
      throw new TypeError('Expected finite float32 components');
    value[i] = component;
  }
  signal?.throwIfAborted();
  return { supported: true, value };
}
