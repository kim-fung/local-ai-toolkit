import { createInterface } from 'node:readline';
import { session } from './chat.mjs';

const manual = 'Manual fallback: write your answer yourself or use a separately verified offline app. Nothing is forwarded automatically.';
const usage = `node examples/chat-console/console.mjs <ollama|llama.cpp|lm-studio> <model> [origin] [--approve-local]
Verify the loopback server, installed model and local-only processing before approval.
Without approval, preview the destination without making a request.`;

function run(args) {
  if (!args.length || args[0] === '--help') return console.log(usage, '\n' + manual);
  const approved = args.at(-1) === '--approve-local';
  if (approved) args.pop();
  if (args.length > 3) throw new Error(usage);
  const chat = session(args[0], args[1], args[2], approved);
  console.log(chat.target);
  console.log('Enter one line per turn. Ctrl+C cancels a reply. /clear resets context. /quit exits.');
  const rl = createInterface({ input: process.stdin, output: process.stdout, historySize: 0, prompt: 'You > ' });
  let active;
  let closed = false;
  function stop() {
    if (active) active.abort();
    else rl.close();
  }
  process.on('SIGINT', stop);
  rl.on('SIGINT', stop);
  rl.on('close', () => {
    closed = true;
    // A pipe can keep the process alive after /quit even with readline paused.
    if (!process.stdin.isTTY) process.stdin.destroy();
    if (process.stdin.isTTY) active?.abort();
    if (!active) process.off('SIGINT', stop);
  });
  rl.on('line', async line => {
    const text = line.trim();
    if (text === '/quit') {
      active?.abort();
      return rl.close();
    }
    if (active) {
      if (text === '/cancel') active.abort();
      else if (text === '/clear') {
        chat.clear();
        active.abort();
      } else console.error('\nStill replying. Line not sent. Use /cancel to stop.');
      return;
    }
    if (text === '/clear') {
      chat.clear();
      console.log('Context cleared.');
    } else if (text === '/cancel') console.log('No reply in progress.');
    else if (text) {
      active = new AbortController();
      process.stdout.write('Assistant > ');
      try {
        await chat.send(text, chunk => process.stdout.write(chunk), active.signal);
        console.log();
      } catch (error) {
        console.error('\n' + error.message);
        if (!active.signal.aborted) {
          console.error(manual);
          if (!process.stdin.isTTY) process.exitCode = 1;
        }
      } finally {
        active = undefined;
      }
    }
    if (closed) process.off('SIGINT', stop);
    else rl.prompt();
  });
  rl.prompt();
}

try { run(process.argv.slice(2)); }
catch (error) {
  console.error(error.message + '\n' + manual);
  process.exitCode = 1;
}
