/*
MIT License

Copyright (c) 2026 Local AI Toolkit contributors

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
*/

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
