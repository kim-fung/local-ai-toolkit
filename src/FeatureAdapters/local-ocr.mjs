/** Keep the approved Uint8Array stable. Supply manual transcript OR an async local provider(image, signal). */
export async function read(image, { manual, provider, signal } = {}) {
  signal?.throwIfAborted();
  if (!(image instanceof Uint8Array) || !image.length) throw new TypeError('Expected nonempty image bytes');
  if (provider === undefined && typeof manual === 'string' && manual.trim()) return manual;
  if (manual !== undefined || typeof provider !== 'function') throw new TypeError('Supply either nonblank manual text or a provider');
  const text = await provider(image, signal);
  signal?.throwIfAborted();
  if (typeof text !== 'string' || !text.trim()) throw new TypeError('Expected a nonblank transcript');
  return text;
}
