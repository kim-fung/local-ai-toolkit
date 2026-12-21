// Test-only worker entry. No runtime dependency, disk image or model access.
const assert = require('node:assert/strict');
const { join } = require('node:path');
const env = { version: '3.8.1' };
class RawImage {
  constructor(data, width, height, channels) {
    assert.deepEqual([width, height, channels], [1, 1, 3]);
    assert.ok(data instanceof Uint8Array);
    assert.equal(data.byteLength, 3); // The backing buffer can include IPC framing.
    this.marker = data[0];
  }
}
async function pipeline(task, model, options) {
  assert.deepEqual(env, {
    version: '3.8.1', allowLocalModels: true, allowRemoteModels: false,
    useFSCache: false, useBrowserCache: false, useCustomCache: false,
    localModelPath: join(__dirname, 'models', '077550ae0729f9af280c9d885ea9b0380fc8e815')
  });
  assert.equal(task, 'image-to-text');
  assert.equal(model, 'Xenova/vit-gpt2-image-captioning');
  assert.deepEqual(options, { device: 'cpu', dtype: 'fp32', local_files_only: true });
  let marker;
  async function generate(image, settings) {
    assert.deepEqual(settings, { max_new_tokens: 32, do_sample: false, num_beams: 1 });
    marker = image.marker;
    if (marker === 1) {
      process.send('synthetic pending'); // Provisional message; no successful exit.
      return new Promise(() => setInterval(() => {}, 1000));
    }
    if (marker === 2) throw new Error('private');
    return [{ generated_text: marker === 3 ? ' ' : ' synthetic ' }];
  }
  generate.dispose = async () => { if (marker === 4) throw new Error('private'); };
  return generate;
}
require('./worker.cjs').start(() => ({ env, RawImage, pipeline }));
