const fs = require('node:fs');
const http = require('node:http');
const path = require('node:path');

const goal = fs.readFileSync(path.join(__dirname, 'capability.txt'), 'utf8').trim();
if (!['chat', 'search'].includes(goal)) throw Error('Unsupported capability');
const notices = ['Returns go in the blue box.', 'Printing is on level two.', 'Hours: weekdays from 9 am.'];
const example = goal === 'chat' ? 'Where is printing?' : 'printing';

function local(prompt, model) {
  return new Promise((resolve, reject) => {
    const request = http.request({
      hostname: '127.0.0.1', port: 11434, path: '/api/generate', method: 'POST', agent: false,
      headers: { 'Content-Type': 'application/json' }, signal: AbortSignal.timeout(60000)
    }, response => {
      response.on('error', reject);
      if (response.statusCode !== 200) {
        response.destroy();
        return reject(Error('Service unavailable'));
      }
      let body = '';
      response.setEncoding('utf8');
      response.on('data', chunk => {
        body += chunk;
        if (body.length > 131072) response.destroy(Error('Response too large'));
      });
      response.on('end', () => {
        try { resolve(JSON.parse(body).response); } catch (error) { reject(error); }
      });
    });
    request.on('error', reject);
    request.end(JSON.stringify({ model, prompt, stream: false, options: { num_predict: 96 } }));
  });
}

async function answer(mode, input, model, generate = local) {
  if (mode === 'search' && typeof input === 'string') input = input.replace(/\s/g, ' ');
  if (!['chat', 'search'].includes(mode) || typeof input !== 'string' || !input.trim() || input.length > 240 || /[\x00-\x1f]/.test(input)) {
    throw Error('Enter a single line of up to 240 characters.');
  }
  const words = mode === 'search' ? input.trim().toLowerCase().split(/\s+/) : input.toLowerCase().match(/[a-z]{4,}/g) || [];
  const hits = notices.filter(note => {
    const matches = word => note.toLowerCase().includes(word);
    return mode === 'search' ? words.every(matches) : words.some(matches);
  });
  let label = 'Sample (no inference)';
  if (mode === 'search' && model !== undefined) {
    label = 'Local inference unavailable for search. No query sent. Sample (no inference)';
  } else if (model !== undefined) {
    if (/^[a-z0-9][a-z0-9._-]*:[a-z0-9][a-z0-9._-]*$/i.test(model) && !/cloud|remote/i.test(model)) {
      const task = 'Answer from these notices in one sentence.';
      try {
        const text = await generate(`${task}\n${notices.join('\n')}\nQuestion: ${input}`, model);
        if (typeof text === 'string' && text.trim()) return `Local model (unverified): ${text.trim()}`;
      } catch { /* Service failure falls back to the same offline rules. */ }
    }
    label = 'Local model unavailable. Check WINAI_MODEL and Ollama. Showing a sample';
  }
  const result = mode === 'chat' && /^hello\b/i.test(input) ? 'Hello! Ask about printing, returns or hours.'
    : hits.length ? (mode === 'chat' ? hits[0] : hits.join('\n')) : 'No match. Try printing, returns or hours.';
  return `${label}: ${result}`;
}

const model = process.argv.includes('--local') ? process.env.WINAI_MODEL || '' : undefined;
module.exports = { goal, example, answer, model };
if (require.main === module) {
  if (goal === 'search' && model !== undefined) process.exitCode = 2;
  answer(goal, example, model).then(text => console.log(`${goal}: ${example}\n${text.replace(/[\x00-\x1f\x7f-\x9f]/g, ' ')}`));
}
