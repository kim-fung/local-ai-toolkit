const form = document.querySelector('form');
const query = document.querySelector('input');
const button = document.querySelector('button');
const result = document.querySelector('[role=status]');
const mode = document.querySelector('#mode');

async function start() {
  const config = await window.desk.setup();
  mode.textContent = config.local ? 'Questions go to local Ollama. Use sample text only.' : 'Offline sample · Three notices, no model calls.';
  if (config.goal === 'search') {
    document.querySelector('label').textContent = 'Search notices by keyword';
    button.textContent = 'Search';
  }
  query.value = config.example;
  button.disabled = false;
  query.select();
}
form.addEventListener('submit', async event => {
  event.preventDefault();
  if (button.disabled) return;
  if (!query.value.trim()) {
    result.textContent = 'Enter a topic, such as printing.';
    query.focus();
    return;
  }
  button.disabled = query.readOnly = true;
  result.textContent = 'Checking notices…';
  try { result.textContent = await window.desk.ask(query.value); }
  catch { result.textContent = 'Could not check notices. Try a shorter question or restart the app.'; }
  finally { button.disabled = query.readOnly = false; query.focus(); }
});
start().catch(() => {
  mode.textContent = 'Desktop connection unavailable.';
  result.textContent = 'Open with run.ps1 instead of a browser.';
  query.disabled = true;
});
