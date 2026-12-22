import { search } from '../javascript/search.mjs';

const library = {
  account: 'reader', revision: 'library-1',
  passages: [
    { id: 'meeting', text: 'The meeting date is not approved.' },
    { id: 'parking', text: 'Charging is available in the garage.' }
  ]
};
let live;
let sequence = 0;
function begin() {
  live = { ...library, requestId: `request-${++sequence}` };
  return live;
}

async function show(query, encode) {
  const hit = await search(query, begin(), () => live, encode ? { encode, minimum: 0.9 } : {});
  console.log(hit ? `${hit.id}: ${hit.text}` : 'No result');
}

await show('APPROVED date');
await show('swimming pool');
await show('garage charging');

// Tiny synthetic vectors demonstrate an explicit provider, not a trained encoder.
const encode = text => text === 'recharge' || text === library.passages[1].text ? [1, 0] : [0, 1];
await show('recharge', encode);
await show('recharge', async text => {
  live = { ...live, passages: [library.passages[0]] };
  return encode(text);
});
await show('recharge', text => { live = { ...live, account: 'another-reader' }; return encode(text); });
await show('recharge', text => { begin(); return encode(text); });

// Map these deliberately injected failures to separate host outcomes.
const controller = new AbortController();
for (const options of [
  { encode() { controller.abort(); throw new Error(); }, minimum: 0.9, signal: controller.signal },
  { encode() { throw new Error(); }, minimum: 0.9 },
  { encode, minimum: 2 }
]) {
  try {
    await search('recharge', begin(), () => live, options);
  } catch (error) {
    if (error.name === 'AbortError') console.log('Cancelled');
    else if (error instanceof TypeError) console.log('Invalid input');
    else console.log('Provider failed');
  }
}
