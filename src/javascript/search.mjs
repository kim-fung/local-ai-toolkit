import { find } from '../SearchAdapter/local-search.mjs';

function valid(value, limit = 256) {
  return typeof value === 'string' && value.length <= limit && value.trim().length > 0;
}

// Copy only the trusted host contract, retaining exact strings and insertion order.
function capture(state) {
  try {
    const { requestId, account, revision, passages } = state;
    if (!valid(requestId) || !valid(account) || !valid(revision) ||
        !Array.isArray(passages) || passages.length > 256) return null;
    const byId = new Map();
    for (let i = 0, count = passages.length; i < count; i++) {
      const { id, text } = passages[i];
      if (!valid(id) || !valid(text, 4096) || byId.has(id)) return null;
      byId.set(id, text);
    }
    return { requestId, account, revision, byId };
  } catch {
    return null;
  }
}

function checkCancellation(signal) {
  if (signal?.aborted) {
    const error = new Error('Search cancelled');
    error.name = 'AbortError';
    throw error;
  }
}

export async function search(query, snapshot, current, options = {}) {
  if (typeof query !== 'string' || query.length > 4096 || typeof current !== 'function' ||
      !options || typeof options !== 'object' || Array.isArray(options)) {
    throw new TypeError('Invalid search arguments');
  }
  let encode, minimum, signal;
  try {
    ({ encode, minimum, signal } = options);
    if (signal !== undefined && !(signal instanceof AbortSignal)) throw new TypeError();
  } catch {
    throw new TypeError('Invalid search options');
  }
  if (encode === undefined ? minimum !== undefined : typeof encode !== 'function' ||
      !Number.isFinite(minimum) || minimum < -1 || minimum > 1) {
    throw new TypeError('Expected an encoder and a minimum between -1 and 1');
  }
  checkCancellation(signal);
  const saved = capture(snapshot);
  if (!saved) throw new TypeError('Invalid search snapshot');
  if (!query.trim() || !saved.byId.size) return null;

  function livePassages() {
    checkCancellation(signal);
    const state = current();
    // An async permission lookup cannot certify state at the instant of return.
    // Observe its rejection even though we refuse to use its eventual value.
    if (typeof state?.then === 'function') {
      Promise.resolve(state).catch(() => {});
      throw new TypeError('Expected synchronous state');
    }
    const live = capture(state);
    checkCancellation(signal);
    return live && live.requestId === saved.requestId && live.account === saved.account &&
      live.revision === saved.revision ? live.byId : null;
  }

  const entries = [...saved.byId];
  const authorized = live => live && entries.every(([id, text]) => live.get(id) === text);
  const revoked = Symbol();
  function guardedEncode(text) {
    if (!authorized(livePassages())) throw revoked;
    return encode(text, signal);
  }

  try {
    const initial = livePassages();
    if (!initial || (encode && !authorized(initial))) return null;
    const index = await find(query, entries.map(([, text]) => text), {
      encode: encode && guardedEncode, minimum, signal
    });
    checkCancellation(signal);
    if (index === null) return null;
    const [id, text] = entries[index];
    return initial.get(id) === text && livePassages()?.get(id) === text ? { id, text } : null;
  } catch (error) {
    checkCancellation(signal);
    if (error === revoked) return null;
    throw new Error('Search failed');
  }
}
