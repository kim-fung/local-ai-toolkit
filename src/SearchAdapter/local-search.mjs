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

// Return a zero-based index into an authorized, immutable snapshot or null.
// Use the same approved local encoder for the entire request. No implicit retries.
export async function find(query, passages, { encode, minimum, signal } = {}) {
  signal?.throwIfAborted();
  const text = query.trim();
  if (!text || !passages.length) return null;
  if (encode === undefined) {
    if (minimum !== undefined) throw new TypeError('A similarity threshold requires an encoder');
    const fold = value => value.toLowerCase().replaceAll('ς', 'σ');
    const terms = fold(text).split(/\s+/);
    const hit = passages.findIndex(line => {
      const folded = fold(line);
      return terms.every(t => folded.includes(t));
    });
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
