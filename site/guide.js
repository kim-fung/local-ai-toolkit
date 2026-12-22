'use strict';
const field = id => document.getElementById(id);
const hosts = [['.opencode','OpenCode'],['.github','Copilot'],['.claude','Claude'],['.agents','Codex']];
const goals = [
  'Search authorized documents. Start with keyword search, cite supporting passages and abstain when evidence is missing. Test revocation.',
  'Draft summaries locally. Keep manual review and check names, quantities and negations.',
  'Extract text from images. Verify required languages and exact numbers. Keep manual entry available.',
  'Describe a scene in a sentence. Test relationships, omissions and invented objects. Keep manual descriptions available.',
  'Diagnose actual device placement. Separate availability from execution, check CPU fallback and report unknowns. Do not start tracing.'
];
const answer = field('answer');
const statusLine = field('status');
function updateHost() {
  const [folder,host] = hosts[field('host').selectedIndex];
  field('path').textContent = `${folder}/skills/windows-local-ai/SKILL.md`;
  field('command').textContent = `pwsh -NoProfile -File ./wlai.ps1 install -HostName ${host} -Project 'C:\\work\\MyApp'`;
}
function updatePrompt() {
  const provider = field('runtime').value;
  answer.textContent = [
    'Use windows-local-ai for my Windows app.', goals[field('goal').selectedIndex],
    provider ? `Keep ${provider}. If it cannot meet the requirements, explain the gap and stop before switching.` : 'Compare a suitable approach with a credible alternative. Preserve working integrations.',
    field('cold').checked ? 'First launch must work offline.' : 'Separate approved setup from disconnected use.',
    'Keep data on this PC. Give me a test plan. Advice only: no edits, downloads, service changes or live tests.'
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

// Index only the local guide, including the text inside closed disclosures.
const query = field('query');
const topic = field('topic');
const groups = Array.from(field('entries').children, section => {
  const title = section.querySelector('h3').textContent;
  topic.add(new Option(title, title));
  const items = Array.from(section.querySelectorAll('details, .gallery li'), row => {
    const folder = row.querySelector('a[href^="../examples/"]')?.getAttribute('href').split('/')[2] ?? '';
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
window.addEventListener('pageshow', filterGuide);
filterGuide();
field('filters').hidden = false;
