/*
MIT License

Copyright (c) 2026 Windows Local AI contributors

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
