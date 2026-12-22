// A closed set of synthetic tickets. No caller-supplied text goes on the wire.
const tickets = new Map([
  ['invoice', ['The demo invoice shows two charges for one toy.', 'billing']],
  ['printer', ['The demo printer keeps jamming.', 'support']],
]);

const routes = new Map([
  ['ollama', ['/api/tags', '/api/chat']],
  ['llama.cpp', ['/v1/models', '/v1/chat/completions']],
  ['lm-studio', ['/v1/models', '/v1/chat/completions']],
]);

const failure = (code, stage) => ({ ok: false, code, stage });
const record = value => value !== null && typeof value === 'object' && !Array.isArray(value);
const remote = value => /cloud|remote/i.test(value);

function approvedOrigin(origin) {
  // Check before URL normalization: no DNS, credentials, escapes or alternate IP spellings.
  if (typeof origin !== 'string') return false;
  const match = /^http:\/\/(?:127\.0\.0\.1|\[::1\]):([1-9]\d{0,4})$/.exec(origin);
  return !!match && Number(match[1]) <= 65535;
}

function checkInventory(body, ollama, model) {
  const entries = ollama ? body.models : body.data;
  const key = ollama ? 'name' : 'id';
  if (!Array.isArray(entries) || entries.some(item =>
    !record(item) || typeof item[key] !== 'string' || !item[key].trim())) return 'invalid-response';
  const matches = entries.filter(item => item[key] === model);
  if (!matches.length) return 'model-missing';
  if (matches.length !== 1) return 'invalid-response';
  const item = matches[0];
  if (item.remote_model || item.remote_host || item.remote || item.cloud ||
      (typeof item.model === 'string' && remote(item.model))) return 'remote-model';
  return null;
}

function readLabel(body, ollama) {
  let message;
  if (ollama) {
    if (body.done !== true || (body.done_reason !== undefined && body.done_reason !== 'stop')) return;
    message = body.message;
  } else {
    if (!Array.isArray(body.choices) || body.choices.length !== 1 ||
        body.choices[0]?.finish_reason !== 'stop') return;
    message = body.choices[0].message;
  }
  if (message?.role !== 'assistant' || typeof message.content !== 'string' ||
      message.tool_calls || message.function_call || message.refusal) return;
  let value;
  try { value = JSON.parse(message.content); } catch { return; }
  if (record(value) && Object.keys(value).length === 1 &&
      ['billing', 'support'].includes(value.label)) return value.label;
}

function prompt(ticket) {
  const content = `Return only JSON: {"label":"billing"} for charges or {"label":"support"} for equipment. Ticket: ${tickets.get(ticket)[0]}`;
  return { role: 'user', content };
}

// Keep the original one-shot caller stateless, including its signal contract.
export function classify(ticket, options = {}) {
  return runTurn(ticket, options, [], 4096);
}

// transport is an explicitly injected, trusted Fetch-compatible function.
async function runTurn(ticket, options, history, maxBytes) {
  const input = tickets.get(ticket);
  if (!input) return failure('invalid-ticket', 'setup');
  if (!record(options)) return failure('invalid-config', 'setup');
  const { vendor, origin, model, localOnlyVerified, transport, signal, timeoutMs = 15000 } = options;
  if (signal != null && (typeof signal.aborted !== 'boolean' ||
      typeof signal.addEventListener !== 'function' || typeof signal.removeEventListener !== 'function')) {
    return failure('invalid-config', 'setup');
  }
  if (signal?.aborted) return failure('cancelled', 'setup');
  if (vendor === 'deterministic') return { ok: true, vendor, label: input[1] };
  if (!routes.has(vendor) || typeof transport !== 'function' ||
      !Number.isInteger(timeoutMs) || timeoutMs < 1 || timeoutMs > 120000) {
    return failure('invalid-config', 'setup');
  }
  if (!approvedOrigin(origin) || localOnlyVerified !== true) return failure('untrusted', 'setup');
  if (typeof model !== 'string' || !/^[\w.-]+(?:\/[\w.-]+)*(?::[\w.-]+)?$/.test(model) ||
      model.length > 200 || model.split(/[/:]/).some(part => /^\.{1,2}$/.test(part))) {
    return failure('invalid-model', 'setup');
  }
  if (remote(model)) return failure('remote-model', 'setup');

  // Only fixed ASCII prompts, normalized labels and validated ASCII model IDs.
  // Serialized length therefore counts UTF-8 bytes, including JSON escapes.
  const messages = [...history, prompt(ticket)];
  let body = JSON.stringify({ model, messages, stream: false });
  while (body.length > maxBytes && messages.length > 1) {
    messages.splice(0, 2);
    body = JSON.stringify({ model, messages, stream: false });
  }
  if (body.length > maxBytes) return failure('request-too-large', 'setup');

  const [listPath, chatPath] = routes.get(vendor);
  const ollama = vendor === 'ollama';
  const controller = new AbortController();
  let stage = 'inventory';
  let stopped;
  let interrupt;
  const interrupted = new Promise(resolve => { interrupt = resolve; });
  function stop(code) {
    if (stopped) return;
    stopped = failure(code, stage);
    interrupt(stopped);
    controller.abort();
  }
  const cancel = () => stop('cancelled');
  signal?.addEventListener('abort', cancel, { once: true });
  const timer = setTimeout(() => stop('timeout'), timeoutMs);

  async function request(path, init) {
    const response = await transport(origin + path, {
      ...init, signal: controller.signal, redirect: 'error', credentials: 'omit', cache: 'no-store',
    });
    if (stopped) return stopped;
    if (response.redirected || (response.url && response.url !== origin + path)) {
      return failure('untrusted', stage);
    }
    if (response.status !== 200) return failure('http-error', stage);
    let body;
    try { body = await response.json(); } catch { return failure('invalid-response', stage); }
    if (!record(body) || 'error' in body) return failure('invalid-response', stage);
    return { ok: true, body };
  }

  async function run() {
    const inventory = await request(listPath, { method: 'GET' });
    if (stopped || !inventory.ok) return stopped ?? inventory;
    const error = checkInventory(inventory.body, ollama, model);
    if (error) return failure(error, stage);

    stage = 'chat'; // From here the server may have acted, even on timeout or failure.
    const result = await request(chatPath, {
      method: 'POST', headers: { 'Content-Type': 'application/json' },
      body,
    });
    if (stopped || !result.ok) return stopped ?? result;
    const label = readLabel(result.body, ollama);
    return label ? { ok: true, vendor, label } : failure('invalid-output', stage);
  }

  try {
    return await Promise.race([run(), interrupted]);
  } catch {
    return stopped ?? failure('transport-error', stage);
  } finally {
    clearTimeout(timer);
    signal?.removeEventListener('abort', cancel);
  }
}

// One review batch per session. Provider settings are pinned at creation.
export function createTicketSession(options, { maxTurns = 6, maxBytes = 1024 } = {}) {
  if (!record(options) || options.signal != null || !Number.isInteger(maxTurns) ||
      maxTurns < 1 || maxTurns > 12 || !Number.isInteger(maxBytes) || maxBytes < 1 || maxBytes > 4096) {
    throw new TypeError('Invalid session settings. Use cancel() to interrupt a session.');
  }
  const config = { ...options };
  const turns = [];
  let active;
  let recoverable;

  function cancel() {
    const pending = active;
    active = undefined;
    recoverable = undefined;
    pending?.abort();
  }

  return {
    cancel,
    clear() {
      turns.length = 0;
      cancel();
    },
    history: () => turns.map(turn => ({ ...turn })),
    // A separate manual suggestion, never inserted as model-authored context.
    recoverOffline() {
      if (!recoverable) return failure('recovery-unavailable', 'setup');
      const ticket = recoverable;
      recoverable = undefined;
      return { ok: true, ticket, vendor: 'deterministic', label: tickets.get(ticket)[1] };
    },
    async send(ticket) {
      if (active) return failure('busy', 'setup');
      recoverable = undefined;
      const turn = new AbortController();
      active = turn;
      try {
        const history = turns.flatMap(({ ticket, label }) => [
          prompt(ticket), { role: 'assistant', content: JSON.stringify({ label }) },
        ]);
        const result = await runTurn(ticket, { ...config, signal: turn.signal }, history, maxBytes);
        // Even a resolved promise can be superseded before this continuation.
        if (active !== turn) {
          const stage = result.ok ? (result.vendor === 'deterministic' ? 'setup' : 'chat') : result.stage;
          return failure('cancelled', stage);
        }
        if (result.ok) {
          turns.push({ ticket, label: result.label, vendor: result.vendor });
          if (turns.length > maxTurns) turns.shift();
        } else if (result.stage === 'inventory' &&
            ['model-missing', 'timeout', 'transport-error'].includes(result.code)) {
          recoverable = ticket;
        }
        return result;
      } finally {
        if (active === turn) active = undefined;
      }
    },
  };
}
