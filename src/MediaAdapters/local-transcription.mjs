/** Supply an approved async provider(audio, signal) returning a transcript. */
export async function transcribe(audio, { provider, signal } = {}) {
  signal?.throwIfAborted();
  if (!(audio instanceof Uint8Array) || !audio.length || audio.length > 16777216)
    throw new TypeError('Expected 1–16777216 audio bytes');
  if (provider == null) return { supported: false, value: null };
  if (typeof provider !== 'function') throw new TypeError('Expected a provider function');

  const text = await provider(audio, signal);
  signal?.throwIfAborted();
  if (typeof text !== 'string' || text.length > 32768 || !text.trim())
    throw new TypeError('Expected a nonblank transcript of at most 32768 characters');
  return { supported: true, value: text };
}
