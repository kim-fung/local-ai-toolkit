'use strict';
const { fork } = require('node:child_process');
const { join } = require('node:path');
const { development, acceptance } = require('./lookup-cases.cjs');
const lookupQuestions = Object.freeze([...development, ...acceptance]);

const probes = ['charging stations', 'Where can I recharge my electric car?', 'How do whales communicate?'];
const passages = [
  'Open the rear printer cover and gently remove any jammed paper.',
  'Electric vehicle charging stations are on the lower level of the parking garage.'
];

// A separate snapshot keeps the original smoke tests and fixture IDs intact.
const records = Object.freeze([`PR-104. ${passages[0]}`, `EV-105. ${passages[1]}`]);
// The host selects a field from a structured request (for example, a form choice).
// These reviewed quotes are bound to this immutable catalogue, never model output.
const facts = [
  { key: 'PR-104', field: 'instructions', quote: passages[0] },
  { key: 'EV-105', field: 'location', quote: 'the lower level of the parking garage' }
];
function citedField(result, field) {
  if (result?.status !== 'ok' || result.mode !== 'hybrid' || !Number.isInteger(result.index)) return null;
  const fact = facts[result.index];
  const source = records[result.index];
  if (!fact || fact.field !== field || !source.startsWith(`${fact.key}. `)) return null;
  const start = source.indexOf(fact.quote);
  if (start < 0) return null;
  return { key: fact.key, field, start, quote: source.slice(start, start + fact.quote.length) };
}
// Accept only complete, positive question forms about a reviewed fact. Never
// strip arbitrary modifiers: a single extra word can change the requested fact.
const location = /^where (?:are the (?:electric vehicle )?charging stations|can i (?:charge|recharge|plug in) my electric car)\??$/;
const instructions = /^how (?:can|do) i (?:clear|remove) (?:a paper jam|jammed paper) (?:in|from) (?:the|my) printer\??$/;
function groundedLookup(query, hit) {
  if (hit?.status === 'cancelled' || hit?.status === 'unavailable') return { status: hit.status };
  const decline = { status: 'abstain' };
  if (typeof query !== 'string' || !/^[a-zA-Z0-9 .?-]{1,120}$/.test(query)) return decline;
  const text = query.trim().toLowerCase().replace(/ +/g, ' ');
  const key = text.match(/^([a-z]+-\d+)\. /);
  const topic = key ? text.slice(key[0].length) : text;
  const field = location.test(topic) ? 'location' : instructions.test(topic) ? 'instructions' : null;
  const fact = citedField(hit, field);
  if (!fact || (key && key[1].toUpperCase() !== fact.key)) return decline;
  return { status: 'hit', source: fact.key, field, quote: fact.quote, start: fact.start };
}

const questions = Object.freeze([
  probes[1], 'How do I clear a paper jam in the printer?',
  'pr-104?', 'EV-105', 'EV-105. Where can I recharge my electric car?',
  probes[2], 'EV-106. Where can I recharge my electric car?',
  'PR-104. Where can I recharge my electric car?',
  'PR-104 or EV-105. Where are the charging stations?',
  'How much do the electric vehicle charging stations cost?'
]);

// Only an unambiguous, standalone catalogue key can bypass semantic ranking.
async function hybrid(find, query, snapshot, options) {
  options.signal.throwIfAborted();
  const keys = query.match(/\b[a-z]+-\d+\b/gi) ?? [];
  if (!keys.length) return find(query, snapshot, options);
  if (keys.length !== 1) return null;
  const prefix = `${keys[0].toUpperCase()}.`;
  const matches = snapshot.filter(line => line.startsWith(prefix));
  if (matches.length !== 1) return null;
  const topic = query.replace(keys[0], '').replace(/^[\s:?!.,]+|[\s:?!.,]+$/g, '');
  if (topic && await find(topic, matches, options) === null) return null;
  return snapshot.indexOf(matches[0]);
}

// Host startup configuration, never taken from a renderer request.
function validateSession(session) {
  if (session !== undefined && (typeof session !== 'string' || !/^[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}$/.test(session))) {
    throw new Error('Invalid staging session');
  }
}

function createCatalogue(session, mode = 'hybrid') {
  if (session === undefined || !['semantic', 'hybrid'].includes(mode)) throw new Error('Invalid catalogue configuration');
  return service(session, (id, session, signal) => run(id, session, signal, mode), questions.length);
}

function createSearch(session, dispatch = run) {
  return service(session, dispatch, probes.length);
}

function createCandidates(session) {
  if (session === undefined) throw new Error('Invalid catalogue configuration');
  return service(session, (id, session, signal) => run(id, session, signal, 'hybrid', true), lookupQuestions.length);
}

function createIntentCandidates(session) {
  if (session === undefined) throw new Error('Invalid catalogue configuration');
  return service(session, (id, session, signal) => run(id, session, signal, 'hybrid', 'intent'),
    require('./intent-cases.cjs').length);
}

function service(session, dispatch, count) {
  validateSession(session);
  let current;
  function cancel() {
    current?.abort();
    current = undefined;
  }
  async function search(id) {
    if (!Number.isInteger(id) || id < 0 || id >= count) throw new Error('Invalid fixture');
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

function run(id, session, signal, catalogue, lookup) {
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
      if (reply || value?.mode !== (catalogue ?? (session ? 'semantic' : 'lexical')) ||
          (value.index !== null && ![0, 1].includes(value.index))) return stop();
      reply = { status: 'ok', mode: value.mode, index: value.index };
    });
    child.once('close', code => {
      clearTimeout(deadline);
      signal.removeEventListener('abort', stop);
      if (!stopped && code === 0 && reply) resolve(reply);
      else reject(new Error('Search unavailable'));
    });
    child.send({ id, session, catalogue, lookup }, error => { if (error) stop(); });
  });
}

module.exports = { createSearch, createCatalogue, hybrid, citedField, records, questions, validateSession,
  createCandidates, createIntentCandidates, lookupQuestions, groundedLookup,
  probes: Object.freeze(probes), passages: Object.freeze(passages) };
