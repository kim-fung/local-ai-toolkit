/** Supply an approved async provider(image, signal) returning { label, score }. */
export async function classify(image, { provider, signal } = {}) {
  signal?.throwIfAborted();
  if (!(image instanceof Uint8Array) || !image.length || image.length > 8388608)
    throw new TypeError('Expected 1–8388608 image bytes');
  if (provider == null) return { supported: false, value: null };
  if (typeof provider !== 'function') throw new TypeError('Expected a provider function');

  const result = await provider(image, signal);
  signal?.throwIfAborted();
  const { label, score } = result ?? {};
  if (typeof label !== 'string' || label.length > 128 || !label.trim()
      || !Number.isFinite(score) || score < 0 || score > 1)
    throw new TypeError('Expected a label and score in [0, 1]');
  signal?.throwIfAborted();
  return { supported: true, value: { label, score } };
}
