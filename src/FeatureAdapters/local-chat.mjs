/** Single turn. Supply manual reply text OR an approved async provider(prompt, signal). Returns the reply unchanged. */
export async function reply(prompt, { manual, provider, signal } = {}) {
  signal?.throwIfAborted();
  if (typeof prompt !== 'string' || !prompt.trim()) throw new TypeError('Expected a nonblank prompt');
  if (provider === undefined && typeof manual === 'string' && manual.trim()) return manual;
  if (manual !== undefined || typeof provider !== 'function') throw new TypeError('Supply either nonblank manual text or a provider');
  const text = await provider(prompt, signal);
  signal?.throwIfAborted();
  if (typeof text !== 'string' || !text.trim()) throw new TypeError('Expected a nonblank reply');
  return text;
}
