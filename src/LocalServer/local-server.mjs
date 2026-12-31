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

async function send(port, path, body, signal) {
  if (!Number.isInteger(port) || port < 1 || port > 65535) throw new RangeError('Use a port from 1 to 65535.');
  const response = await fetch(`http://127.0.0.1:${port}${path}`, {
    method: body ? 'POST' : 'GET',
    headers: body ? { 'Content-Type': 'application/json' } : {},
    body: body && JSON.stringify(body),
    redirect: 'error', credentials: 'omit', signal,
  });
  if (response.status !== 200) throw new Error(`The server answered ${response.status}.`);
  return response.json();
}

/** The model names this server accepts. Ports are usually 11434 for Ollama and 1234 for LM Studio. */
export async function listModels(port, { signal } = {}) {
  const reply = await send(port, '/v1/models', undefined, signal);
  if (!Array.isArray(reply?.data)) throw new Error('The server did not list its models.');
  return reply.data.map(model => model?.id).filter(id => typeof id === 'string' && id);
}

/** Sends one message and returns the whole reply. Throws if the reply was cut off. */
export async function ask(port, model, message, { signal } = {}) {
  if (typeof model !== 'string' || !model.trim() || typeof message !== 'string' || !message.trim()) throw new TypeError('Give a model name and a message.');
  if (/cloud$/i.test(model)) throw new Error('That name is used for online models. Choose one saved on this PC.');
  // Check first, because some servers download or load another model for an unknown name.
  if (!(await listModels(port, { signal })).includes(model)) throw new Error('The server does not list that model.');
  const reply = await send(port, '/v1/chat/completions', {
    model, stream: false, temperature: 0, messages: [{ role: 'user', content: message }],
  }, signal);
  // LM Studio answers with the loaded model if the chosen one cannot chat.
  if (reply?.model !== undefined && reply.model !== model) throw new Error('The server used a different model. Choose one that can chat.');
  const choice = reply?.choices?.[0];
  if (typeof choice?.message?.content !== 'string') throw new Error('The server sent an unexpected reply.');
  if (choice.finish_reason !== 'stop') throw new Error('The reply was cut off.');
  if (!choice.message.content.trim()) throw new Error('The reply was empty.');
  return choice.message.content;
}
