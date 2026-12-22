/** Supply an approved async provider(image, signal) returning a description. */
export async function caption(image, { provider, signal } = {}) {
  signal?.throwIfAborted();
  if (!(image instanceof Uint8Array) || !image.length || image.length > 8388608)
    throw new TypeError('Expected 1–8388608 image bytes');
  if (provider == null) return { supported: false, value: null };
  if (typeof provider !== 'function') throw new TypeError('Expected a provider function');

  const text = await provider(image, signal);
  signal?.throwIfAborted();
  if (typeof text !== 'string' || text.length > 2048 || !text.trim())
    throw new TypeError('Expected a nonblank caption of at most 2048 characters');
  return { supported: true, value: text };
}
