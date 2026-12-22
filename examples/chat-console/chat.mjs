import { request } from 'node:http';

const compatible = {
  list: '/v1/models', chat: '/v1/chat/completions',
  models: body => body.data, key: 'id',
  decode(line) {
    if (!line || line.startsWith(':')) return;
    if (!line.startsWith('data:')) throw invalid();
    const data = line.slice(5).trim();
    if (data === '[DONE]') return { done: true };
    const body = JSON.parse(data);
    const choice = body?.choices?.[0];
    if (body?.error || !choice?.delta || body.choices.length !== 1 ||
        (choice.finish_reason && choice.finish_reason !== 'stop')) throw invalid();
    return { message: choice.delta };
  },
};

const providers = new Map([
  ['llama.cpp', { ...compatible, port: 8080 }],
  ['lm-studio', { ...compatible, port: 1234 }],
  ['ollama', {
    port: 11434, list: '/api/tags', chat: '/api/chat',
    models: body => body.models, key: 'name',
    decode(line) {
      if (!line) return;
      const body = JSON.parse(line);
      if (body?.error || typeof body?.done !== 'boolean' ||
          (body.done_reason && body.done_reason !== 'stop')) throw invalid();
      return { message: body.message, done: body.done };
    },
  }],
]);

class ChatError extends Error {}
const invalid = () => new ChatError('Invalid or incomplete reply. Check the provider and context size.');
const remote = () => new ChatError('Remote model blocked. Choose a verified local model.');

// Literal loopback only. Disable connection pooling and proxy-aware global agents.
function open(url, signal, payload) {
  return new Promise((resolve, reject) => {
    const req = request(url, {
      agent: false, signal, method: payload ? 'POST' : 'GET',
      headers: payload ? { 'Content-Type': 'application/json' } : {},
    }, resolve);
    req.on('error', reject);
    req.end(payload && JSON.stringify(payload));
  });
}

async function* lines(url, signal, payload) {
  const response = await open(url, signal, payload);
  try {
    if (response.statusCode !== 200) {
      throw new ChatError(`Service returned HTTP ${response.statusCode}. Check the server, model and access policy.`);
    }
    let bytes = 0;
    let pending = '';
    const decoder = new TextDecoder('utf-8', { fatal: true });
    for await (const chunk of response) {
      bytes += chunk.length;
      if (bytes > 2_000_000) throw invalid();
      pending += decoder.decode(chunk, { stream: true });
      const parts = pending.split('\n');
      pending = parts.pop();
      for (const part of parts) yield part.trim();
    }
    pending += decoder.decode();
    if (pending) yield pending.trim();
  } finally {
    response.destroy();
  }
}

export function session(provider, model, origin, approved) {
  const api = providers.get(provider);
  if (!api) throw new ChatError('Choose ollama, llama.cpp or lm-studio.');
  origin ??= `http://127.0.0.1:${api.port}`;
  const match = /^http:\/\/(?:127\.0\.0\.1|\[::1\]):([1-9]\d{0,4})$/.exec(origin);
  if (!match || Number(match[1]) > 65535) throw new ChatError('Use a literal loopback HTTP origin with a port.');
  if (!model || model.length > 200 || !/^[\w.-]+(?:\/[\w.-]+)*(?::[\w.-]+)?$/.test(model) ||
      model.split(/[/:]/).some(part => /^\.{1,2}$/.test(part))) throw new ChatError('Specify the exact installed model ID.');
  if (/cloud|remote/i.test(model)) throw remote();
  const target = `${provider} / ${model} at ${origin}`;
  if (approved !== true) throw new ChatError(`No request sent. Verify local-only execution for ${target} before adding --approve-local.`);

  let history = [];
  // Hold the single turn slot through cleanup, including after clear().
  let active;
  return {
    target,
    clear() {
      history = [];
      active?.abort();
    },
    async send(content, write, cancel) {
      if (active) throw new ChatError('Turn in progress. Wait for it to settle before sending again.');
      if (content.length > 8192) throw new ChatError('Shorten the message to 8192 characters.');
      const turn = new AbortController();
      const signal = AbortSignal.any([turn.signal, cancel, AbortSignal.timeout(120_000)]);
      active = turn;
      try {
        signal.throwIfAborted();
        let inventory = '';
        for await (const line of lines(origin + api.list, signal)) inventory += line + '\n';
        signal.throwIfAborted();
        const models = api.models(JSON.parse(inventory));
        if (!Array.isArray(models)) throw invalid();
        const matches = models.filter(entry => entry?.[api.key] === model);
        if (!matches.length) throw new ChatError('Model missing. Load it locally or restart with an installed ID.');
        if (matches.length !== 1) throw invalid();
        const item = matches[0];
        if (item.remote_host || item.remote_model || item.remote || item.cloud || /remote|cloud/i.test(item.model)) throw remote();

        const messages = [...history, { role: 'user', content }];
        let reply = '';
        for await (const line of lines(origin + api.chat, signal, { model, messages, stream: true })) {
          // Aborting the socket does not remove frames already decoded in lines().
          signal.throwIfAborted();
          const frame = api.decode(line);
          if (!frame) continue;
          const message = frame.message;
          if (message) {
            const text = message.content ?? '';
            if (typeof text !== 'string' || message.tool_calls || message.function_call || message.refusal ||
                (message.role && message.role !== 'assistant')) throw invalid();
            // Model output is text, never terminal commands or escape sequences.
            const safe = text.replace(/[\x00-\x08\x0b-\x1f\x7f-\x9f\u202a-\u202e\u2066-\u2069]/g, '');
            if (safe) write(safe);
            reply += safe;
          }
          signal.throwIfAborted();
          if (frame.done && reply.trim()) {
            history = [...messages, { role: 'assistant', content: reply }].slice(-12);
            return;
          }
          if (frame.done || !message) throw invalid();
        }
        throw invalid();
      } catch (error) {
        if (turn.signal.aborted) throw new ChatError('Context cleared. Turn discarded.');
        if (cancel.aborted) throw new ChatError('Cancelled. Turn discarded.');
        if (signal.aborted) throw new ChatError('Timed out. Check the server and retry.');
        if (error instanceof ChatError) throw error;
        if (error instanceof SyntaxError || error instanceof TypeError) throw invalid();
        throw new ChatError('Service unavailable or disconnected. Check the local server and port.');
      } finally {
        active = undefined;
      }
    },
  };
}
