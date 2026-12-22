'use strict';
const assert = require('node:assert/strict');
const { beginCitation } = require('./reader.cjs');
const { development, acceptance } = require('./lookup-cases.cjs');
const { groundedLookup, createCandidates, lookupQuestions } = require('./search.cjs');

const sets = [
  ['development', development, ['EV-105','PR-104','EV-105',null,null,null,null,null,'EV-105',null]],
  ['acceptance', acceptance, ['EV-105','PR-104','EV-105',null,null,null,null,null,'PR-104',null]]
];

// Independent of citedField and its fact table. Offsets include the catalogue key.
const evidence = {
  'EV-105': { index: 1, field: 'location', start: 50, quote: 'the lower level of the parking garage' },
  'PR-104': { index: 0, field: 'instructions', start: 8,
    quote: 'Open the rear printer cover and gently remove any jammed paper.' }
};
function assertEvidence(result, target) {
  assert.ok(evidence[target], `Unexpected hit for target ${target}`);
  const { index, field, start, quote } = evidence[target];
  assert.equal(result.field, field);
  assert.equal(result.quote, quote);
  assert.equal(result.start, start);
  assert.ok(records[index].startsWith(`${target}. `));
  assert.equal(records[index].slice(result.start, result.start + quote.length), quote);
}
function assertHit(result, target) {
  assert.equal(result.status, 'hit');
  assert.equal(result.source, target);
  assertEvidence(result, target);
}

async function compare(session) {
  const candidates = createCandidates(session);
  let id = 0;
  for (const [name, queries, targets] of sets) {
    const counts = () => ({ hits:0, falseAccepts:0, refusals:0, misses:0, wrongIds:0 });
    const hybrid = counts(), grounded = counts(), sources = new Set();
    function score(row, actual, target) {
      if (target === null) row[actual === null ? 'refusals' : 'falseAccepts']++;
      else if (actual === null) row.misses++;
      else if (actual === target) row.hits++;
      else row.wrongIds++;
    }
    assert.equal(queries.length, targets.length);
    for (const [i, query] of queries.entries()) {
      const hit = await candidates.search(id++);
      assert.equal(hit.status, 'ok');
      const baseline = hit.index === null ? null : records[hit.index].split('.')[0];
      const result = groundedLookup(query, hit);
      assert.ok(['hit','abstain'].includes(result.status));
      const actual = result.status === 'hit' ? result.source : null;
      if (result.status === 'hit') {
        assertHit(result, targets[i]);
        assert.equal(actual, baseline);
        sources.add(actual);
      }
      score(hybrid, baseline, targets[i]);
      score(grounded, actual, targets[i]);
      console.log(`${name} ${i}: hybrid ${baseline}, grounded ${actual}, expected ${targets[i]}`);
    }
    console.log(name, { hybrid, grounded });
    assert.equal(grounded.wrongIds + grounded.falseAccepts, 0);
    assert.ok(grounded.hits >= 3 && sources.size === 2);
  }
  await assert.rejects(candidates.search(id), /Invalid fixture/);
}
const { createSearch, createCatalogue, hybrid, citedField, questions, records } = require('./search.cjs');

async function compareIntent(session) {
  const prompts = require('./intent-cases.cjs');
  const { createIntentCandidates } = require('./search.cjs');
  const { review } = require('./review.cjs');
  const ev = { source:'EV-105', field:'location' }, pr = { source:'PR-104', field:'instructions' };
  const choices = [ev,ev,ev,pr,pr,pr,undefined,undefined,
    {...ev,field:'price'},{...pr,field:'toner'},ev,ev,ev,pr,ev,pr];
  const changes = [{allowed:{}},{cancelled:true},{index:'v2'},{active:'new'}];
  const state = {active:'demo',index:'v1',account:'A',cancelled:false,
    allowed:{'EV-105':records[1],'PR-104':records[0]}};
  const fake = index => ({ search: async () => ({status:'ok',mode:'hybrid',index}) });
  const service = session && createIntentCandidates(session);
  assert.equal(prompts.length, choices.length);
  assert.equal(new Set(prompts).size,prompts.length);
  // The revocation control reuses a historical bare key, not a paraphrase.
  assert.deepEqual(prompts.filter(q => [...lookupQuestions,...questions].includes(q)),['EV-105']);
  let candidates = 0, grammar = 0, confirmed = 0, negativeCandidates = 0;
  for (const [id, query] of prompts.entries()) {
    assert.match(query, /^[a-zA-Z0-9 .,?!'-]{1,120}$/);
    const choice = choices[id];
    const index = [1,1,1,0,0,0,1,null,1,0,null,null,1,0,1,0][id];
    let hit;
    const present = await review({async search(request) {
      hit = await (service || fake(index)).search(request);
      return hit;
    }},id,state);
    assert.equal(hit.status,'ok');
    const live = {...state,...changes[id-12]};
    const candidate = present(live);
    const answer = present(live,choice);
    const old = groundedLookup(query,hit);
    if (session) console.log(`intent ${id}: raw ${hit.index}, ${candidate.status}, grammar ${old.status}, ${answer.status}`);
    if (id >= 12 || hit.index === null) assert.deepEqual(candidate,{status:'abstain'});
    else {
      const source = hit.index === 1 ? ev.source : pr.source;
      assert.deepEqual(candidate,{status:'candidate',source,passage:records[hit.index],revision:'v1'});
      if (id < 6 && source === choice.source) candidates++;
      if (id >= 6) negativeCandidates++;
    }
    if (old.status === 'hit') {
      assert.ok(id < 6);
      assertHit(old,choice.source);
      grammar++;
    }
    if (id < 6 && candidate.source === choice.source) {
      assert.equal(answer.status,'confirmed-field');
      assert.equal(answer.source,choice.source);
      assert.equal(answer.passage,candidate.passage);
      assert.equal(answer.revision,'v1');
      assertEvidence(answer,choice.source);
      confirmed++;
    } else assert.deepEqual(answer,choice ? {status:'abstain'} : candidate);
  }
  console.log(session ? 'CPU intent' : 'Synthetic intent (scripted indices)',
    {candidates,grammar,confirmed,negativeCandidates});
  assert.equal(candidates,6);
  assert.equal(confirmed,6);
  if (session) {
    await assert.rejects(service.search(prompts.length), /Invalid fixture/);
    return;
  }
  const present = await review(fake(1),0,state);
  for (const change of [...changes,{account:'B'},{allowed:{'EV-105':'edited'}}]) {
    for (const choice of [undefined,ev]) assert.deepEqual(present({...state,...change},choice),{status:'abstain'});
  }
  for (const choice of [null,pr,{...ev,source:pr.source},{...ev,field:'instructions'},
    {...ev,quote:'invented'},Object.create(ev),[ev],'location']) {
    assert.deepEqual(present(state,choice),{status:'abstain'});
  }
  for (const status of ['cancelled','unavailable']) {
    const show = await review({search:async () => ({status,index:1,mode:'hybrid'})},0,state);
    assert.deepEqual(show(state,ev),{status});
  }
  const denied = await review(fake(1),0,{...state,allowed:{}});
  assert.deepEqual(denied(state,ev),{status:'abstain'});
  for (const index of [0,null,'1',2]) assert.deepEqual((await review(fake(index),0,state))(state,ev),{status:'abstain'});
}

async function check() {
  const lexical = createSearch();
  if (process.argv.length === 2) {
    await compareIntent();
    const state = {active:'r1',account:'A',index:'v1',cancelled:false,allowed:{x:'Plan not approved.'}};
    const display = beginCitation(state);
    const reply = {id:'r1',index:'v1',source:'x',quote:'approved'};
    assert.deepEqual(display(reply,state), {source:'x',passage:'Plan not approved.'});
    for (const change of [{account:'B'},{index:'v2'},{active:'r2'},{cancelled:true},{cancelled:0},
      {allowed:{}},{allowed:[]},{allowed:{x:'Plan approved.'}},{allowed:Object.create(state.allowed)}]) {
      assert.equal(display(reply,{...state,...change}),null);
    }
    for (const change of [{id:'r2'},{index:'v2'},{source:'constructor'},{quote:'plan'},{quote:''},{quote:1}]) {
      assert.equal(display({...reply,...change},state),null);
    }
    state.allowed.x = 'Plan approved.';
    state.allowed.y = 'approved';
    assert.equal(display(reply,state),null);
    assert.equal(display({...reply,source:'y'},state),null);
    assert.throws(() => beginCitation({...state,cancelled:null}),TypeError);
    assert.throws(() => beginCitation({...state,allowed:{x:'a'.repeat(4097)}}),RangeError);
    for (const bad of [null, false, 'invalid', 1, []]) {
      assert.equal(display(bad,state),null);
      assert.equal(display(reply,bad),null);
    }
    for (const allowed of [{' ':'passage'},{x:'  '},Object.fromEntries(Array.from({length:257},(_,i)=>[i,'p']))]) {
      assert.throws(() => beginCitation({...state,allowed}),RangeError);
    }
    assert.equal(display({...reply,quote:' '},{...state,allowed:{x:'Plan not approved.'}}),null);
    console.log('PASS display: full context, live account, revision, cancellation, passage and revocation checks');
    const hit = { status: 'ok', mode: 'hybrid', index: 1 };
    assert.deepEqual(lookupQuestions, [...development,...acceptance]);
    assert.equal(new Set([...lookupQuestions,...questions]).size, 20 + questions.length);
    for (const query of lookupQuestions) assert.match(query, /^[a-zA-Z0-9 .,?!'-]{1,120}$/);
    assert.throws(() => createCandidates(), /Invalid catalogue/);
    for (const [, queries, targets] of sets) {
      const sources = new Set();
      let hits = 0;
      for (const [i, target] of targets.entries()) {
        if (target === null) continue;
        const { index } = evidence[target];
        const result = groundedLookup(queries[i], {...hit,index});
        if (result.status === 'hit') {
          assertHit(result, target);
          sources.add(target);
          hits++;
        } else assert.deepEqual(result, {status:'abstain'});
        assert.deepEqual(groundedLookup(queries[i], {...hit,index:1-index}), {status:'abstain'});
      }
      assert.ok(hits >= 3 && sources.size === 2);
    }
    const unsupported = sets.flatMap(([, queries, targets]) => queries.filter((_, i) => targets[i] === null));
    for (const query of [...unsupported, questions[9], 'EV-105', '', null]) {
      for (const index of [0,1,null]) assert.deepEqual(groundedLookup(query,{...hit,index}), {status:'abstain'});
    }
    assertHit(groundedLookup(questions[4], hit), 'EV-105');
    for (const status of ['cancelled','unavailable']) {
      assert.deepEqual(groundedLookup(development[0], {status}), {status});
    }
    assert.deepEqual(groundedLookup(development[0], {...hit,index:null}), {status:'abstain'});
    assert.deepEqual(groundedLookup(development[0], {...hit,mode:'semantic'}), {status:'abstain'});
    console.log('PASS grounded lookup: reviewed questions, original IDs, unsupported and stale results');
    const location = citedField(hit, 'location');
    assert.equal(location.key, 'EV-105');
    assertEvidence(location, 'EV-105');
    for (const field of ['price', 'hours', 'instructions', '__proto__', undefined]) assert.equal(citedField(hit, field), null);
    for (const change of [{status:'cancelled'}, {status:'unavailable'}, {index:null}, {index:0}, {index:2}, {index:'1'}, {mode:'semantic'}]) {
      assert.equal(citedField({...hit,...change}, 'location'), null);
    }
    assert.throws(() => createCatalogue(), /Invalid catalogue/);
    const options = { signal: new AbortController().signal };
    for (const text of [...records, ...questions]) assert.match(text, /^[a-zA-Z0-9 .,?!'-]{1,120}$/);
    const unexpected = () => assert.fail('Unexpected ranking');
    assert.equal(await hybrid(unexpected, 'pr-104?', records, options), 0);
    assert.equal(await hybrid(unexpected, 'PR-104', [records[0], records[0]], options), null);
    assert.equal(await hybrid(unexpected, 'PR-1040', records, options), null);
    assert.equal(await hybrid(unexpected, 'PR-104 EV-105', records, options), null);
    assert.equal(await hybrid(async (query, subset) => {
      assert.equal(query, 'parking');
      assert.deepEqual(subset, [records[1]]);
      return null;
    }, 'EV-105. parking', records, options), null);
    assert.throws(() => createSearch('../not-a-session'), /Invalid staging/);
    for (const bad of [-1, 3, 0.5, null, '0', { id: 0, path: 'x' }]) {
      await assert.rejects(lexical.search(bad), /Invalid fixture/);
    }
    const pending = lexical.search(0);
    lexical.cancel();
    assert.deepEqual(await pending, { status: 'cancelled' });

    // Simulate a job that completes successfully despite cancellation.
    const delayed = createSearch(undefined, async id => ({ status: 'ok', index: id }));
    const old = delayed.search(0);
    const newer = delayed.search(1);
    assert.deepEqual(await old, { status: 'cancelled' });
    assert.equal((await newer).index, 1);

    const broken = createSearch(undefined, async () => { throw new Error('private diagnostics'); });
    assert.deepEqual(await broken.search(0), { status: 'unavailable' });
    // Explicitly select lexical after failure, never silently lower the threshold.
    assert.deepEqual(await lexical.search(0), { status: 'ok', mode: 'lexical', index: 1 });
    assert.deepEqual(await lexical.search(1), { status: 'ok', mode: 'lexical', index: null });
    console.log('PASS guards: fixture IDs, cancel, stale reply, failure, lexical hit and miss (no model)');
    return;
  }
  assert.equal(process.argv.length, 4);
  assert.equal(process.argv[2], '--local');
  const local = createSearch(process.argv[3]);
  for (const [id, index] of [[1, 1], [2, null]]) {
    const result = await local.search(id);
    assert.deepEqual(result, { status: 'ok', mode: 'semantic', index });
    console.log(`PASS MiniLM CPU: fixture ${id} -> ${index ?? 'abstain'}`);
  }
  const expected = [1, 0, 0, 1, 1, null, null, null, null, null];
  assert.equal(expected.length, questions.length);
  const modes = ['semantic', 'hybrid'];
  const services = modes.map(mode => createCatalogue(process.argv[3], mode));
  await assert.rejects(services[1].search(questions.length), /Invalid fixture/);
  for (const [id, target] of expected.entries()) {
    const state = {active:`lookup-${id}`,account:'reader',index:'catalogue-1',cancelled:false,
      allowed:{'PR-104':records[0],'EV-105':records[1]}};
    const display = beginCitation(state);
    // Alternate first runner. Report errors against labels, not just agreement.
    const results = [];
    for (const i of [id % 2, 1 - id % 2]) {
      const start = Date.now();
      const result = await services[i].search(id);
      const ms = Date.now() - start;
      assert.equal(result.status, 'ok');
      assert.equal(result.mode, modes[i]);
      results[i] = result.index;
      if (i === 1 && [0,1,9].includes(id)) {
        const field = id === 0 ? 'location' : id === 1 ? 'instructions' : 'price';
        const citation = citedField(result, field);
        assert.equal(citation?.key ?? null, id === 0 ? 'EV-105' : id === 1 ? 'PR-104' : null);
        if (citation) assertEvidence(citation, id === 0 ? 'EV-105' : 'PR-104');
        const reply = citation && {id:state.active,index:state.index,source:citation.key,quote:citation.quote};
        assert.deepEqual(display(reply,state),citation ? {source:citation.key,passage:records[target]} : null);
        assert.equal(display(reply,{...state,allowed:{}}),null);
        assert.equal(display(reply,{...state,account:'different'}),null);
        console.log(`Structured ${field}: ${citation?.key ?? 'abstain'}`);
      }
      console.log(`${id} ${result.mode}: ${result.index} (${ms} ms), expected ${target}`);
    }
    if (id < 2 || id === 5 || id === 9) assert.equal(results[1], results[0]);
    if (id !== 9) assert.equal(results[1], target); // Unpriced charging is a diagnostic, not an entailment test.
  }
  await compare(process.argv[3]);
  await compareIntent(process.argv[3]);
}
// An unresolved Promise alone cannot keep Node alive. Fail closed on early exit.
process.exitCode = 1;
check().then(() => { process.exitCode = 0; }, error => console.error(error));
