const fs = require('node:fs');
const assert = require('node:assert/strict');
const parseReport = require('./report.js');
const source = fs.readFileSync(`${__dirname}/../inference-bench/workers.txt`, 'utf8').replaceAll('\r\n', '\n').trimEnd();
const { FP32, Compact } = parseReport(source);
assert.equal(FP32.length + Compact.length, 8);
assert.equal(Math.max(...FP32.map(w => w.cold)), 417.157);
assert.equal(Math.min(...Compact.map(w => w.memory)), 116.89);
assert.equal(Math.max(...Compact.map(w => w.cases['10/2'].throughput)), 713.37);
assert.equal(Math.max(...FP32.map(w => w.cases['130/2'].p95)), 52.337);
assert.deepEqual(parseReport(source.replaceAll('\n', '\r\n') + '\r\n'), { FP32, Compact });
for (const invalid of ['', source + '\nextra', source.replace('pair=1', 'pair=2'),
  source.replace('417.157', '001.000'), source.replace('267.11', '0.00'),
  source.replace('observed=1', 'observed=2'), source.replace('4.842', '4.840'),
  source.replace('4.652', '9.652'), source.replace('198.45', 'NaN'),
  source.replace('tokens=10 limit=1', 'tokens=130 limit=1')]) {
  assert.throws(() => parseReport(invalid));
}
const snapshot = `// Generated from ../inference-bench/workers.txt by test.cjs --refresh\nconst recorded = ${JSON.stringify(source)};\n`;
const path = `${__dirname}/recorded.js`;
if (process.argv.includes('--refresh')) fs.writeFileSync(path, snapshot);
assert.equal(fs.readFileSync(path, 'utf8').replaceAll('\r\n', '\n'), snapshot);
console.log('PASS: recorded data, report checks and snapshot parity');
