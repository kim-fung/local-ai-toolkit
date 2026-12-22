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
