'use strict';
const copy = document.getElementById('copy');
const commands = document.getElementById('commands');
const copied = document.getElementById('copied');
copy.hidden = false;
copy.addEventListener('click', async () => {
  try {
    await navigator.clipboard.writeText(commands.textContent);
    copied.textContent = 'Copied';
  } catch {
    window.getSelection()?.selectAllChildren(commands);
    copied.textContent = 'Selected. Press Ctrl+C to copy.';
  }
  setTimeout(() => { copied.textContent = ''; }, 4000);
});
