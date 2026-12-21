const { fork } = require('node:child_process');
const { isAbsolute, join, win32 } = require('node:path');

// The host supplies an already oriented, opaque sRGB preview. Never serialize
// the original handle: it could contain unrelated metadata or a pooled buffer.
function preview({ width, height, rgb }) {
  if (![width, height].every(n => Number.isInteger(n) && n > 0 && n <= 1024) ||
      !(rgb instanceof Uint8Array) || rgb.length !== width * height * 3) {
    throw new Error('Invalid preview');
  }
  return { width, height, rgb: new Uint8Array(rgb) };
}

// All startup parameters are trusted host constants. Tests observe the real fork.
exports.createCaptioner = settings => supervise({ worker: join(__dirname, 'worker.cjs'), ...settings }, 'cpu', isAbsolute);
exports.createWindowsCaptioner = settings => supervise(settings, 'windows', win32.isAbsolute);

function supervise({ enabled, nodePath,
  worker, timeoutMs = 60_000, spawnWorker = fork }, selected, absolute) {
  return async function describeLocal(handle, { signal, device }) {
    if (enabled !== true || device !== selected || signal.aborted ||
        !absolute(nodePath) || !absolute(worker) ||
        !Number.isInteger(timeoutMs) || timeoutMs < 1 || timeoutMs > 300_000) {
      throw new Error('Captioning unavailable');
    }
    const image = preview(handle);
    return new Promise((resolve, reject) => {
      const child = spawnWorker(worker, [], {
        execPath: nodePath, execArgv: [], serialization: 'advanced',
        stdio: ['ignore', 'ignore', 'ignore', 'ipc'],
        env: process.platform === 'win32' ? { SystemRoot: process.env.SystemRoot } : {}
      });
      let stopped = false, caption;
      function stop() {
        if (stopped) return;
        stopped = true;
        child.kill('SIGKILL');
      }
      const timer = setTimeout(stop, timeoutMs);
      signal.addEventListener('abort', stop, { once: true });
      child.on('error', stop);
      child.on('message', value => {
        if (caption !== undefined || typeof value !== 'string' || !value.trim() || value.length > 500) stop();
        else caption = value;
      });
      // A reply, kill request or IPC error alone cannot release a service slot.
      child.once('close', code => {
        clearTimeout(timer);
        signal.removeEventListener('abort', stop);
        if (!stopped && code === 0 && caption !== undefined) resolve(caption);
        else reject(new Error('Captioning unavailable'));
      });
      try {
        child.send(image, error => { if (error) stop(); });
      } catch { stop(); }
    });
  };
}
