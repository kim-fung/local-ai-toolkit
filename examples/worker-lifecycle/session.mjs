// One owner per window. Each request owns an independent, disposable worker.
// Only a confirmed release restores capacity; cancelling a waiter is insufficient.
export function createSession(open, { capacity = 2, startupMs = 5000, inferenceMs = 30000 } = {}) {
  if (typeof open !== 'function' || !Number.isSafeInteger(capacity) || capacity < 1 ||
      [startupMs, inferenceMs].some(ms => !Number.isInteger(ms) || ms < 1 || ms > 2147483647)) {
    throw new TypeError('Invalid worker policy');
  }
  let active, allocated = 0, closed = false, failedReleases = 0;
  let state = { status: 'idle' };

  function stop(status) {
    const prior = active;
    active = undefined;
    const stopped = { status };
    state = stopped;
    if (prior) {
      clearTimeout(prior.timer);
      prior.finish(status);
      prior.controller.abort();
    }
    return stopped;
  }

  async function execute(job, input) {
    let worker;
    const { signal } = job.controller;
    const timeout = () => { if (active === job) stop('timeout'); };
    try {
      job.timer = setTimeout(timeout, startupMs);
      worker = await open(signal);
      if (active !== job) return;
      clearTimeout(job.timer);
      if (typeof worker?.dispose !== 'function') throw Error();
      state = { status: 'running' };
      job.timer = setTimeout(timeout, inferenceMs);
      const value = await worker.run(input, signal);
      if (active !== job) return;
      if (typeof value !== 'string' || !value.trim()) throw Error();
      active = undefined;
      state = { status: 'ready', value };
      job.finish('ready');
    } catch {
      if (active === job) stop('unavailable');
    } finally {
      clearTimeout(job.timer);
      try {
        if (worker != null) await worker.dispose();
        allocated--;
      } catch {
        // The handle may still be live. Quarantine its slot for this session.
        failedReleases++;
      }
    }
  }

  return {
    request(input) {
      if (closed) return Promise.resolve('closed');
      const stopped = stop('superseded');
      // A synchronous abort listener may have cleared, closed or replaced this intent.
      if (state !== stopped) return Promise.resolve(closed ? 'closed' : 'superseded');
      if (allocated >= capacity) {
        state = { status: 'busy' };
        return Promise.resolve('busy');
      }
      state = { status: 'starting' };
      allocated++;
      return new Promise(finish => {
        active = { finish, controller: new AbortController() };
        void execute(active, input);
      });
    },
    clear() { if (!closed) stop('idle'); },
    close() { closed = true; stop('closed'); },
    snapshot() { return { ...state, allocated, failedReleases }; }
  };
}
