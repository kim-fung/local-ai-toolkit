'use strict';
const byId = id => document.getElementById(id);
const original = parseReport(recorded);
let report = original;

function element(tag, text) {
  const node = document.createElement(tag);
  if (text !== undefined) node.textContent = text;
  return node;
}

function render() {
  const pair = Number(byId('pair').value);
  const key = `${byId('tokens').value}/${byId('limit').value}`;
  const groups = Object.entries(report).map(([name, workers]) => {
    const selected = pair ? [workers[pair - 1]] : workers;
    return { name, rows: selected.map(w => ({ ...w, ...w.cases[key] })) };
  });
  byId('scope').textContent = pair
    ? `Pair ${pair} · ${pair % 2 ? 'FP32' : 'Compact'} ran first. Single observations cannot show run-to-run spread.`
    : 'Ranges show the minimum and maximum across four workers per export, not confidence intervals. Select a pair to inspect individual values.';
  byId('overlap').textContent = 'Peak concurrent calls observed: ' + groups.map(({name, rows}) =>
    `${name} ${[...new Set(rows.map(r => r.observed))].sort().join('–')}`).join(' · ');

  function metric(label, field, unit, digits = 3) {
    const line = element('div');
    line.className = 'metric';
    const title = element('h3', label);
    title.append(element('small', `${unit} · ${field === 'throughput' ? 'higher' : 'lower'} is better`));
    line.append(title);
    const scale = Math.max(...groups.flatMap(g => g.rows.map(row => row[field])));
    const bars = element('div');
    for (const { name, rows } of groups) {
      const values = rows.map(row => row[field]);
      const low = Math.min(...values), high = Math.max(...values);
      const row = element('div');
      row.className = 'series';
      const track = element('div');
      track.setAttribute('aria-hidden', 'true');
      const range = element('i');
      range.style.left = `${100 * low / scale}%`;
      range.style.right = `${100 * (1 - high / scale)}%`;
      track.append(range);
      const value = pair ? high.toFixed(digits) : `${low.toFixed(digits)}–${high.toFixed(digits)}`;
      row.append(element('strong', name), track, element('span', value));
      bars.append(row);
    }
    line.append(bars);
    return line;
  }
  byId('warm').replaceChildren(metric('Median (p50)', 'p50', 'ms'), metric('Tail (p95)', 'p95', 'ms'),
    metric('Throughput', 'throughput', 'requests/s', 2));
  byId('cold').replaceChildren(metric('Cold total', 'cold', 'ms'), metric('Session setup', 'session', 'ms'),
    metric('First embedding', 'first', 'ms'), metric('Peak working set', 'memory', 'MiB', 2));
}

function show(data) {
  report = data;
  byId('source').textContent = data === original
    ? 'Recorded run · Windows x64 · .NET 11.0.1 · ORT 1.28.3 · 640 measured warm calls'
    : 'Imported run · Environment unverified · 640 measured warm calls · In memory only';
  byId('reset').disabled = data === original;
  byId('error').textContent = '';
  render();
}

for (const select of document.querySelectorAll('select')) select.onchange = render;
byId('reset').onclick = () => show(original);
const file = byId('file');
byId('import').onclick = () => file.click();
file.onchange = async () => {
  const input = file.files[0];
  file.value = '';
  if (!input) return;
  byId('import').disabled = byId('reset').disabled = true;
  try {
    if (input.size > 65536) throw Error('File exceeds 64 KiB.');
    const text = await input.text().catch(() => { throw Error('Could not read file.'); });
    show(parseReport(text));
  } catch (error) {
    byId('error').textContent = `${error.message} Run unchanged. Choose a complete sanitized workers.txt file.`;
  } finally {
    byId('import').disabled = false;
    byId('reset').disabled = report === original;
    byId('import').focus();
  }
};
show(original);
