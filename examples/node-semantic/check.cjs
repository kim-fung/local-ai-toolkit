'use strict';
const assert = require('node:assert/strict');
const { beginCitation } = require('./reader.cjs');
const { createSearch, createCatalogue, hybrid, citedField, questions, records } = require('./search.cjs');

async function check() {
  const lexical = createSearch();
  if (process.argv.length === 2) {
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
    const location = citedField(hit, 'location');
    assert.equal(location.key, 'EV-105');
    assert.equal(location.quote, 'the lower level of the parking garage');
    assert.equal(records[1].slice(location.start, location.start + location.quote.length), location.quote);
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
}
// An unresolved Promise alone cannot keep Node alive. Fail closed on early exit.
process.exitCode = 1;
check().then(() => { process.exitCode = 0; }, error => console.error(error));
