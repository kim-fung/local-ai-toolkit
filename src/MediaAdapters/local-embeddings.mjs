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
