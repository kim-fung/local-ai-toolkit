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

// Chats with a model through the server that Ollama or LM Studio runs on this PC.
// The app must already be running. Only 127.0.0.1 is contacted, but that app could still
// pass a request on, so check its settings before sending private text.

const maxReply = 4 * 1024 * 1024;
// Ollama 0.40 and LM Studio Bionic 1.2 both say: request (1240 tokens) exceeds the available context size (1024 tokens).
const tooLongError = /exceeds the (?:available )?context (?:size|length|window)(?: \((\d{1,9}) tokens\))?/i;

async function send(port, path, body, { signal, timeoutMs = 600_000 }) {
  if (!Number.isInteger(port) || port < 1 || port > 65535) throw new RangeError('Use a port from 1 to 65535.');
  if (!Number.isInteger(timeoutMs) || timeoutMs < 1 || timeoutMs > 86_400_000) throw new RangeError('Use a timeout from 1 to 86400000 milliseconds.');
  const clock = AbortSignal.timeout(timeoutMs);
  const response = await fetch(`http://127.0.0.1:${port}${path}`, {
    method: body ? 'POST' : 'GET',
    headers: body ? { 'Content-Type': 'application/json' } : {},
    body: body && JSON.stringify(body),
    redirect: 'error', credentials: 'omit', signal: signal ? AbortSignal.any([signal, clock]) : clock,
  });
  const parts = [];
  let length = 0;
  for await (const part of response.body ?? []) {
    if ((length += part.length) > maxReply) throw new Error('The reply was too long.');
    parts.push(part);
  }
  const text = Buffer.concat(parts).toString('utf8');
  const tooLong = response.status === 400 && tooLongError.exec(text);
  if (tooLong) throw new Error(`The text is longer than the model's limit${tooLong[1] ? ` of ${tooLong[1]} tokens` : ''}. Use shorter text, or raise the context length in the app that runs the model.`);
  if (response.status !== 200) throw new Error(`The server answered ${response.status}.`);
  try { return JSON.parse(text); }
  catch { throw new Error('The server sent an unexpected reply.'); }
}

/**
 * The model names this server accepts. Ports are usually 11434 for Ollama and 1234 for LM Studio.
 * Each request stops after timeoutMs, 10 minutes if not given, because loading a large model is slow.
 */
export async function listModels(port, options = {}) {
  const reply = await send(port, '/v1/models', undefined, options);
  if (!Array.isArray(reply?.data)) throw new Error('The server did not list its models.');
  return reply.data.map(model => model?.id).filter(id => typeof id === 'string' && id);
}

// Ollama usually refuses a text that is over its limit. It can also drop the start, with any instruction there, and only its log says so.
// It keeps half the limit and 2 or 3 tokens more, so a prompt of that size was probably cut. Another Ollama version may differ.
async function limitIfCut(port, model, reply, options) {
  const used = reply.usage?.prompt_tokens;
  if (reply.system_fingerprint !== 'fp_ollama' || !Number.isInteger(used)) return 0;
  try {
    const { models } = await send(port, '/api/ps', undefined, { ...options, timeoutMs: 5000 });
    return models.find(item => item.name === model && Math.abs(Math.floor(item.context_length / 2) + 2 - used) <= 1)?.context_length ?? 0;
  } catch (error) {
    if (options.signal?.aborted) throw error;
    return 0; // The answer stands if this cannot be checked.
  }
}

/** Sends one message and returns the whole reply. Throws if the reply was cut off. */
export async function ask(port, model, message, options = {}) {
  if (typeof model !== 'string' || !model.trim() || typeof message !== 'string' || !message.trim()) throw new TypeError('Give a model name and a message.');
  if (/cloud$/i.test(model)) throw new Error('That name is used for online models. Choose one saved on this PC.');
  // Check first, because some servers download or load another model for an unknown name.
  if (!(await listModels(port, options)).includes(model)) throw new Error('The server does not list that model.');
  const reply = await send(port, '/v1/chat/completions', {
    model, stream: false, temperature: 0, messages: [{ role: 'user', content: message }],
  }, options);
  // LM Studio answers with the loaded model if the chosen one cannot chat. For a plain name it may add the version, as in "name@q4_k_m".
  if (reply?.model !== undefined && reply.model !== model && !`${reply.model}`.startsWith(`${model}@`)) {
    throw new Error(`The server used ${reply.model} instead. Unload it there and try again, or choose a model that can chat.`);
  }
  const choice = reply?.choices?.[0];
  if (typeof choice?.message?.content !== 'string') throw new Error('The server sent an unexpected reply.');
  if (choice.finish_reason !== 'stop') throw new Error('The reply was cut off.');
  if (!choice.message.content.trim()) throw new Error('The reply was empty.');
  const limit = await limitIfCut(port, model, reply, options);
  if (limit) throw new Error(`Ollama probably dropped the start of the text, because it is longer than its limit of ${limit} tokens. Use shorter text, or raise the context length in Ollama's settings.`);
  return choice.message.content;
}
