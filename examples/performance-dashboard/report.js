// Mirror inference-bench/test.ps1. Reject the whole report on any mismatch.
function parseReport(text) {
  const lines = text.replace(/^\uFEFF/, '').replace(/\r?\n$/, '').split(/\r?\n/);
  if (lines.length !== 48) throw Error('Expected 48 worker rows.');
  const ms = '(\\d{1,12}\\.\\d{3})';
  const rate = '(\\d{1,12}\\.\\d{2})';
  const startup = new RegExp(`^coldMs=${ms} sessionMs=${ms} firstMs=${ms}$`);
  const peak = new RegExp(`^peakWorkingSetMiB=${rate}$`);
  const warm = new RegExp(`^tokens=(10|130) limit=([12]) observed=([12]) n=20 p50Ms=${ms} p95Ms=${ms} requestsPerSec=${rate} sortedMs=([0-9.,]+)$`);
  const sample = new RegExp(`^${ms}$`);
  const workers = { FP32: [], Compact: [] };
  let row = 0;
  function check(ok) {
    if (!ok) throw Error(`Invalid data or worker order at row ${row}.`);
  }
  for (let pair = 1; pair <= 4; pair++) {
    const order = pair % 2 ? ['FP32', 'Compact'] : ['Compact', 'FP32'];
    for (const name of order) {
      const prefix = `pair=${pair} export=${name} `;
      function read(pattern) {
        const line = lines[row++];
        const match = line.startsWith(prefix) && line.slice(prefix.length).match(pattern);
        check(match);
        return match.slice(1);
      }
      const [cold, session, first] = read(startup).map(Number);
      check(cold > 0 && session > 0 && first > 0 &&
        Math.round(session * 1000) + Math.round(first * 1000) <= Math.round(cold * 1000) + 1);
      const cases = {};
      for (let i = 0; i < 4; i++) {
        const [tokens, limit, observed, p50, p95, throughput, list] = read(warm);
        const key = `${tokens}/${limit}`;
        const values = list.split(',');
        check(!cases[key] && +observed <= +limit && +throughput > 0 && values.length === 20);
        check(values.every((v, j) => sample.test(v) && +v > 0 && (!j || +v >= +values[j - 1])));
        check(+values[9] === +p50 && +values[18] === +p95);
        cases[key] = { observed: +observed, p50: +p50, p95: +p95, throughput: +throughput };
      }
      const [memory] = read(peak).map(Number);
      check(memory > 0);
      workers[name].push({ cold, session, first, memory, cases });
    }
  }
  return workers;
}

if (typeof module !== 'undefined') module.exports = parseReport;
