/** Leading nonblank lines or an approved async provider(source, maxLines, signal). Returns trimmed lines joined with LF. */
export async function summarize(source, { maxLines = 3, provider, signal } = {}) {
  signal?.throwIfAborted();
  if (typeof source !== 'string' || !source.trim()) throw new TypeError('Expected nonblank source text');
  if (!Number.isInteger(maxLines) || maxLines < 1 || maxLines > 2147483647) throw new RangeError('Expected positive int32 maxLines');
  if (provider !== undefined && typeof provider !== 'function') throw new TypeError('Expected a provider function');
  const text = provider === undefined ? source : await provider(source, maxLines, signal);
  signal?.throwIfAborted();
  if (typeof text !== 'string' || !text.trim()) throw new TypeError('Expected a nonblank summary');
  const lines = [];
  for (const [line] of text.matchAll(/[^\r\n]+/g)) {
    signal?.throwIfAborted();
    if (!line.trim()) continue;
    if (lines.length === maxLines) throw new RangeError('Summary exceeds maxLines');
    lines.push(line.trim());
    if (provider === undefined && lines.length === maxLines) break;
  }
  return lines.join('\n');
}
