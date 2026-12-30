'use strict';
const field = id => document.getElementById(id);
const menu = field('menu');
menu.hidden = false;
menu.addEventListener('click', () => {
  menu.setAttribute('aria-expanded', String(menu.getAttribute('aria-expanded') !== 'true'));
});
field('tasks').addEventListener('click', event => {
  if (event.target.closest('a') && !event.ctrlKey && !event.metaKey && !event.shiftKey && !event.altKey) {
    menu.setAttribute('aria-expanded', 'false');
  }
});
menu.closest('header').addEventListener('keydown', event => {
  if (event.key === 'Escape' && menu.getAttribute('aria-expanded') === 'true' && menu.offsetWidth) {
    menu.setAttribute('aria-expanded', 'false');
    menu.focus();
  }
});
const hosts = [['.opencode','OpenCode'],['.github','Copilot'],['.claude','Claude'],['.agents','Codex']];
const checks = [
  field('host-check').textContent,
  'In GitHub Copilot CLI, inspect /skills list and request local-ai-toolkit from this project.',
  'In Claude Code, inspect /skills and try /local-ai-toolkit for the standalone copy.',
  'In Codex, check /skills from this project and try $local-ai-toolkit.'
];
const goals = [
  'Search authorized documents. Start with keyword search, cite supporting passages and abstain when evidence is missing. Test revocation.',
  'Draft chat replies or summaries locally. Keep manual review and check names, quantities and negations.',
  'Extract text from images. Verify required languages and exact numbers. Keep manual entry available.',
  'Describe a scene in a sentence. Test relationships, omissions and invented objects. Keep manual descriptions available.',
  'Diagnose actual device placement. Separate availability from execution, check CPU fallback and report unknowns. Do not start tracing.',
  'Classify images locally. Check preprocessing, labels and uncertain results. Keep manual tagging available.',
  'Plan an offline model update. Verify the asset and index versions and show how to recover after an interrupted update without restoring revoked access.',
  'Evaluate answer quality with synthetic examples. Include unsupported questions and score missing evidence separately from incorrect answers.',
  'Transcribe a synthetic audio clip locally. Check language support, cancellation and retention. Keep playback available and do not access the microphone.'
];
const answer = field('answer');
const statusLine = field('status');
function chooseWorkflow(announce = false) {
  const journey = field('journey');
  for (const section of field('workflows').children) section.hidden = section.id !== journey.value;
  field('view-task').setAttribute('href', `#${journey.value}`);
  field('journey-status').textContent = announce ? `Showing instructions: ${journey.selectedOptions[0].textContent}.` : '';
}
field('journey').addEventListener('change', () => chooseWorkflow(true));
chooseWorkflow();
field('chooser').hidden = false;

const stack = field('stack');
for (const example of document.querySelectorAll('#tutorials details[id]')) {
  const title = example.querySelector('summary').firstChild.textContent.trim();
  stack.add(new Option(title, example.id));
}
function updateRecipe() {
  // Keep the fragment relative so the same-hash recovery handler binds below.
  field('recipe').setAttribute('href', `#${stack.value}`);
}
stack.addEventListener('change', updateRecipe);
updateRecipe();
field('stack-picker').hidden = false;

const modelQuery = field('model-query');
function compareModels() {
  const words = modelQuery.value.trim().toLowerCase().split(/\s+/);
  let matches = 0;
  for (const row of field('model-list').rows) {
    const text = row.textContent.toLowerCase();
    row.hidden = !words.every(word => text.includes(word));
    if (!row.hidden) matches++;
  }
  field('model-count').textContent = matches ? `${matches} ${matches === 1 ? 'model' : 'models'}` : 'No matches. Try a shorter name.';
}
modelQuery.addEventListener('input', compareModels);
field('clear-models').addEventListener('click', () => {
  modelQuery.value = '';
  compareModels();
  modelQuery.focus();
});
compareModels();
field('model-tools').hidden = false;

// Named inventory and SDK commands must not renumber older command links.
let commandIndex = 0;
for (const block of document.querySelectorAll('pre:not(#path), .request')) {
  const button = document.createElement('button');
  button.textContent = block.matches('.request') ? 'Copy prompt' : block.textContent.includes('\n') ? 'Copy commands' : 'Copy command';
  const purpose = block.dataset.copy || block.closest('details')?.querySelector('summary')?.textContent.trim();
  if (purpose) button.setAttribute('aria-label', `${button.textContent}: ${purpose}`);
  if (!block.id?.endsWith('-command')) {
    block.id ||= `command-${commandIndex}`;
    commandIndex++;
  }
  button.setAttribute('aria-describedby', block.id);
  const message = document.createElement('span');
  message.setAttribute('role', 'status');
  const actions = document.createElement('div');
  actions.className = 'copy-actions';
  actions.append(button, message);
  block.after(actions);
  block.tabIndex = -1;
  button.addEventListener('click', async () => {
    const text = block.textContent;
    try {
      await navigator.clipboard.writeText(text);
      if (text === block.textContent) message.textContent = 'Copied.';
    } catch {
      block.focus();
      window.getSelection()?.selectAllChildren(block);
      message.textContent = 'Copy manually from the block above.';
    }
  });
}
function updateHost() {
  const [folder,host] = hosts[field('host').selectedIndex];
  field('host-check').textContent = checks[field('host').selectedIndex];
  field('path').textContent = `${folder}/skills/local-ai-toolkit/SKILL.md`;
  for (const [id, action] of [['command','install'], ['verify-command','verify']]) {
    const block = field(id);
    block.textContent = `./lait agents ${action} --host-name ${host} --project 'C:\\work\\MyApp'`;
    block.nextElementSibling.querySelector('span').textContent = '';
  }
}
function updatePrompt() {
  const provider = field('runtime').value;
  const goal = field('goal').selectedIndex;
  for (const [index, example] of Array.from(field('practice').children).entries()) example.hidden = index !== goal;
  answer.textContent = [
    'Use local-ai-toolkit for my Windows app.', goals[goal],
    provider ? `Keep ${provider}. If it cannot meet the requirements, explain the gap and stop before switching.` : 'Compare a suitable approach with a credible alternative. Preserve working integrations.',
    field('cold').checked ? 'First launch must work offline.' : 'Separate approved setup from disconnected use.',
    'Keep data on this PC. Give me a synthetic test with an expected result, a fallback and what remains unverified. Advice only: no edits, downloads, service changes or live tests.'
  ].join(' ');
  statusLine.textContent = '';
}
field('host').addEventListener('change', updateHost);
for (const id of ['runtime','goal','cold']) field(id).addEventListener('change', updatePrompt);
field('copy').addEventListener('click', async () => {
  const text = answer.textContent;
  try {
    await navigator.clipboard.writeText(text);
    if (text === answer.textContent) statusLine.textContent = 'Prompt copied.';
  } catch {
    answer.focus();
    const selection = window.getSelection();
    selection?.selectAllChildren(answer);
    statusLine.textContent = selection?.toString() === answer.textContent
      ? 'Prompt selected. Use your device’s Copy command.' : 'Select the prompt above and copy it manually.';
  }
});
updateHost();
updatePrompt();
for (const id of ['agent-picker','prompt-options','copy']) field(id).hidden = false;

// Index only the local guide, including the text inside closed disclosures.
const query = field('query');
const topic = field('topic');
const groups = Array.from(field('entries').children, section => {
  const title = section.querySelector('h3').textContent;
  topic.add(new Option(title, title));
  const items = Array.from(section.querySelectorAll('details, .gallery li'), row => {
    const folder = row.querySelector('a[href^="../../examples/"]')?.getAttribute('href').split('/')[3] ?? '';
    return { row, text: `${title} ${row.textContent} ${folder}`.toLowerCase() };
  });
  return { section, title, items };
});
function filterGuide() {
  const words = query.value.toLowerCase().trim().split(/\s+/);
  let matches = 0;
  for (const {section, title, items} of groups) {
    const before = matches;
    for (const {row, text} of items) {
      row.hidden = (topic.value !== '' && topic.value !== title) || !words.every(word => text.includes(word));
      if (!row.hidden) matches++;
    }
    section.hidden = matches === before;
  }
  field('count').textContent = matches ? `${matches} ${matches === 1 ? 'result' : 'results'}`
    : 'No matches. Try fewer words or clear filters.';
}
query.addEventListener('input', filterGuide);
topic.addEventListener('change', filterGuide);
field('reset').addEventListener('click', () => {
  query.value = topic.value = '';
  filterGuide();
  query.focus();
});
// A filtered-out destination must still be reachable via links and browser history.
function revealTopic(hash, restoring = false) {
  const target = field(hash.slice(1));
  const workflow = target?.closest('#workflows > section');
  if (workflow) {
    const wasHidden = workflow.hidden;
    if (wasHidden) {
      field('journey').value = workflow.id;
      chooseWorkflow();
    }
    if (!restoring) {
      const destination = target === workflow ? workflow.querySelector('h3') : target;
      destination.tabIndex = -1;
      destination.focus({preventScroll:true});
    }
    if (wasHidden || !restoring) target.scrollIntoView();
  }
  const example = target?.matches('#tutorials details[id]');
  if ((example || target?.parentElement === field('entries')) && (query.value || topic.value)) {
    query.value = topic.value = '';
    filterGuide();
    target.scrollIntoView();
  }
  if (example) {
    stack.value = target.id;
    updateRecipe();
  }
  if (example || target?.matches('.trials details[id]')) {
    target.open = true;
    const summary = target.querySelector('summary');
    const active = document.activeElement;
    if (restoring && active !== document.body && active !== summary) return;
    summary.focus({preventScroll:true});
    target.scrollIntoView();
    if (restoring) {
      // Restored scroll offsets can reflect a different set of open disclosures.
      requestAnimationFrame(() => {
        if (document.activeElement !== summary || location.hash !== hash || !target.open) return;
        const {top, bottom} = summary.getBoundingClientRect();
        if (top < 0 || bottom > window.innerHeight) target.scrollIntoView();
      });
    }
  }
}
window.addEventListener('hashchange', () => revealTopic(location.hash));
window.addEventListener('pageshow', () => {
  updateRecipe();
  chooseWorkflow();
  compareModels();
  updateHost();
  updatePrompt();
  filterGuide();
  revealTopic(location.hash, true);
});
for (const link of document.querySelectorAll('a[href^="#"]')) {
  link.addEventListener('click', event => {
    // Changed fragments go through hashchange; repeat visits need explicit recovery.
    if (link.hash === location.hash && !event.ctrlKey && !event.metaKey && !event.shiftKey && !event.altKey) {
      // Native repeat navigation would move focus back off the heading or summary.
      const target = field(link.hash.slice(1));
      if (target?.closest('#workflows > section') || target?.matches('#tutorials details[id], .trials details[id]')) {
        event.preventDefault();
      }
      revealTopic(link.hash);
    }
  });
}
filterGuide();
field('filters').hidden = false;
