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
