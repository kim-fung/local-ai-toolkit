// Plain data only. Don't run getters while checking a reply or copying identity.
function field(record, name) {
  return Object.getOwnPropertyDescriptor(record, name)?.value;
}

function valid(text, limit) {
  return typeof text === 'string' && text.length <= limit && text.trim() !== '';
}

function identity(record) {
  if (!record || Object.getPrototypeOf(record) !== Object.prototype) return;
  const account = field(record, 'account');
  const item = field(record, 'item');
  const revision = field(record, 'revision');
  if (valid(account, 256) && valid(revision, 256) && typeof item === 'string' &&
      /^[A-Za-z0-9_-]{1,64}$/.test(item)) return Object.freeze({ account, item, revision });
}

const manualOnly = Symbol();

function normalize(text) {
  // Include next-line (U+0085) alongside JS whitespace and BOM, matching the .NET desk.
  if (typeof text !== 'string' || text.length > 500) return '';
  return text.replace(/^[\s\u0085]+|[\s\u0085]+$/gu, '');
}

function suggestion(reply) {
  if (!reply || Object.getPrototypeOf(reply) !== Object.prototype) return;
  const count = Reflect.ownKeys(reply).length;
  const status = field(reply, 'status');
  if (status === 'unavailable' && count === 1) return manualOnly;
  if (status === 'ok' && count === 2) {
    const caption = field(reply, 'caption');
    return normalize(caption);
  }
}

function synchronous(value) {
  if (typeof value?.then === 'function') {
    Promise.resolve(value).catch(() => {});
    throw new TypeError('Expected a synchronous callback');
  }
  return value;
}

export function createCaptionSession({ current, describe, publish }) {
  if (![current, describe, publish].every(fn => typeof fn === 'function')) {
    throw new TypeError('Expected caption callbacks');
  }
  let owner;
  let generation;
  let closed = false;

  // Install ownership before calling out. Even abort listeners can start a request.
  function replace(next) {
    generation = next?.token;
    const prior = owner;
    owner = next;
    prior?.finish('cancelled');
    prior?.controller.abort();
    if (owner === next) synchronous(publish(null));
  }

  function cancel() {
    if (closed) return;
    try { replace(undefined); } catch { /* Never expose host diagnostics. */ }
  }

  function dispose() {
    if (closed) return;
    closed = true;
    try { replace(undefined); } catch { /* Already permanently closed. */ }
    // An uncooperative worker may still retain its continuation.
    current = describe = publish = undefined;
  }

  function authorized(job, target) {
    const live = synchronous(current());
    const now = identity(live);
    if (now && now.account === target.account && now.item === target.item &&
        now.revision === target.revision && field(live, 'allowed') === true &&
        owner === job) return live;
  }

  async function run(job, target) {
    if (owner !== job || !target || !authorized(job, target)) return 'blank';
    const reply = await describe(target, { token: job.token, signal: job.controller.signal });
    if (owner !== job) return 'cancelled';
    const result = suggestion(reply);
    if (!result || owner !== job) return 'blank';
    const live = authorized(job, target);
    if (!live) return 'blank';
    const manual = result === manualOnly;
    const caption = manual ? normalize(field(live, 'manual')) : result;
    if (!caption || owner !== job) return 'blank';
    try {
      synchronous(publish(Object.freeze({ token: job.token, source: manual ? 'manual' : 'generated',
        caption })));
    } catch {
      if (owner === job) synchronous(publish(null));
      return 'blank';
    }
    return 'shown';
  }

  function request(selection) {
    if (closed) return Promise.resolve('cancelled');
    return new Promise(resolve => {
      const job = { token: Symbol(), controller: new AbortController(), finish };
      function finish(status) {
        if (owner === job) owner = undefined;
        resolve(status);
      }
      // Snapshot before clear can mutate the selection. A proxy trap that
      // reenters during capture must not supersede the nested action.
      generation = job.token;
      let target;
      try { target = identity(selection); } catch { /* Invalid selection. */ }
      if (generation !== job.token) return finish('cancelled');
      try {
        replace(job);
        // Settlement of the caller doesn't depend on provider cooperation. Keep
        // observing late rejections, but never clear or publish for an old job.
        run(job, target).then(finish, () => finish('blank'));
      } catch {
        finish('blank');
      }
    });
  }

  return Object.freeze({ request, cancel, dispose });
}
