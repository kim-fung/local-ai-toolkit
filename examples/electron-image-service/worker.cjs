const { join } = require('node:path');

const revision = '077550ae0729f9af280c9d885ea9b0380fc8e815';

async function caption({ width, height, rgb }, { env, pipeline, RawImage }) {
  if (env.version !== '3.8.1') throw new Error('Unsupported runtime');
  Object.assign(env, {
    allowLocalModels: true, allowRemoteModels: false,
    useFSCache: false, useBrowserCache: false, useCustomCache: false,
    localModelPath: join(__dirname, 'models', revision)
  });
  const generate = await pipeline('image-to-text', 'Xenova/vit-gpt2-image-captioning', {
    device: 'cpu', dtype: 'fp32', local_files_only: true
  });
  try {
    const image = new RawImage(rgb, width, height, 3);
    const [result] = await generate(image, { max_new_tokens: 32, do_sample: false, num_beams: 1 });
    const text = result?.generated_text;
    if (typeof text !== 'string' || !text.trim() || text.length > 500) throw new Error('Invalid caption');
    return text.trim();
  } finally {
    await generate.dispose();
  }
}

function start(load) {
  process.once('disconnect', () => process.exit(1));
  process.once('message', async image => {
    try {
      const text = await caption(image, await load());
      process.send(text, error => process.exit(error ? 1 : 0));
    } catch {
      process.exit(1);
    }
  });
}

exports.start = start;
if (require.main === module && process.send) start(() => import('@huggingface/transformers'));
