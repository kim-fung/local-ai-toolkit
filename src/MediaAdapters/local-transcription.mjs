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
