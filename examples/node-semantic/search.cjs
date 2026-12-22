'use strict';
const { fork } = require('node:child_process');
const { join } = require('node:path');

const probes = ['charging stations', 'Where can I recharge my electric car?', 'How do whales communicate?'];
const passages = [
  'Open the rear printer cover and gently remove any jammed paper.',
  'Electric vehicle charging stations are on the lower level of the parking garage.'
];

// Host startup configuration, never taken from a renderer request.
function validateSession(session) {
  if (session !== undefined && (typeof session !== 'string' || !/^[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}$/.test(session))) {
    throw new Error('Invalid staging session');
  }
}

function createSearch(session, dispatch = run) {
  validateSession(session);
  let current;
  function cancel() {
    current?.abort();
    current = undefined;
  }
  async function search(id) {
    if (!Number.isInteger(id) || id < 0 || id >= probes.length) throw new Error('Invalid fixture');
    cancel();
    const ticket = current = new AbortController();
    try {
      const result = await dispatch(id, session, ticket.signal);
      // Even a successful reply queued just before replacement is obsolete.
      return ticket === current ? result : { status: 'cancelled' };
    } catch {
      return { status: ticket === current ? 'unavailable' : 'cancelled' };
    } finally {
      if (ticket === current) current = undefined;
    }
  }
  return { search, cancel };
}

function run(id, session, signal) {
  return new Promise((resolve, reject) => {
    const { SystemRoot, TEMP, ProgramFiles } = process.env;
    const child = fork(join(__dirname, 'worker.cjs'), [], {
      execArgv: [], env: { SystemRoot, TEMP, ProgramFiles, DOTNET_CLI_TELEMETRY_OPTOUT: '1' },
      stdio: ['ignore', 'ignore', 'ignore', 'ipc']
    });
    let reply, stopped = false;
    function stop() {
      if (stopped) return;
      stopped = true;
      // Let the worker reap the encoder and close its own channel.
      if (child.connected) child.send('cancel', () => {});
    }
    const deadline = setTimeout(stop, 30000);
    signal.addEventListener('abort', stop, { once: true });
    child.on('error', stop);
    child.on('message', value => {
      if (reply || !['lexical', 'semantic'].includes(value?.mode) ||
          (value.index !== null && ![0, 1].includes(value.index))) return stop();
      reply = { status: 'ok', mode: value.mode, index: value.index };
    });
    child.once('close', code => {
      clearTimeout(deadline);
      signal.removeEventListener('abort', stop);
      if (!stopped && code === 0 && reply) resolve(reply);
      else reject(new Error('Search unavailable'));
    });
    child.send({ id, session }, error => { if (error) stop(); });
  });
}

module.exports = { createSearch, validateSession, probes: Object.freeze(probes), passages: Object.freeze(passages) };
