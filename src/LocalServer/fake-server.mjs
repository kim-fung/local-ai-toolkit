// A made-up server for tests. The model name chooses how it behaves. Prints its port, then waits.
import { createServer } from 'node:http';

let hits = 0;
const chat = (content, finish_reason = 'stop', model) => JSON.stringify({ model, choices: [{ finish_reason, message: { role: 'assistant', content } }] });
const server = createServer((request, response) => {
  let body = '';
  request.on('data', chunk => { body += chunk; });
  request.on('end', () => {
    const send = (status, text, headers = {}) => { response.writeHead(status, headers); response.end(text); };
    if (request.url === '/v1/models') return send(200, JSON.stringify({ data: ['good', 'cut', 'empty', 'odd', 'broken', 'moved', 'fails', 'huge', 'slow', 'swapped', 'pair', 'pair@q4_k_m', 'pair@q8_0', 'text-embed'].map(id => ({ id })) }));
    if (request.url === '/hits') return send(200, JSON.stringify({ hits }));
    if (request.url === '/elsewhere') { hits++; return send(200, chat('should not be read')); }
    const { model, messages, stream } = JSON.parse(body);
    switch (model) {
      case 'pair@q8_0':
      case 'good': return send(200, chat(`${messages.length} ${messages[0].role} ${stream}: ${messages[0].content}`, 'stop', model));
      case 'pair': return send(200, chat('any version', 'stop', 'pair@q4_k_m'));
      case 'pair@q4_k_m': return send(200, chat('unclear version', 'stop', 'pair'));
      case 'swapped': return send(200, chat('from another model', 'stop', 'good'));
      case 'cut': return send(200, chat('half an ans', 'length'));
      case 'empty': return send(200, chat('  '));
      case 'odd': return send(200, '{"choices":[]}');
      case 'broken': return send(200, 'not json');
      case 'moved': return send(307, '', { Location: '/elsewhere' });
      case 'fails': return send(500, '{}');
      case 'huge': return send(200, chat('x'.repeat(5 << 20)));
      default: // slow: never answers
    }
  });
});
server.listen(0, '127.0.0.1', () => console.log(server.address().port));
