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
