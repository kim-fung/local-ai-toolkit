const { win32, posix } = require('node:path');
const { install } = require('./service.cjs');

// Main-only startup inputs. Platform overrides and spawnWorker are test seams.
function select({ optedIn, resourcesPath, makePreview, load = require,
  platform = process.platform, arch = process.arch, preferWindows, verifyWindows,
  allowCpu, verifyCpu, spawnWorker }) {
  const windows = platform === 'win32';
  const pilot = windows && preferWindows === true;
  const path = windows ? win32 : posix;
  if (optedIn !== true || typeof makePreview !== 'function' ||
      typeof resourcesPath !== 'string' || !path.isAbsolute(resourcesPath) ||
      (windows && !/^[a-z]:[\\/]/i.test(resourcesPath)) ||
      resourcesPath.split(/[\\/]/).some(part => part === '..' || /\.asar$/i.test(part))) return;

  function qualified(pack) {
    return pack?.platform === platform && pack.arch === arch && pack.protocol === 1 &&
      pack.verified === true && pack.localOnly === true && pack.ready === true;
  }

  if (pilot && ['x64', 'arm64'].includes(arch) &&
      typeof verifyWindows === 'function') {
    const root = path.join(resourcesPath, 'caption-windows', arch);
    try {
      // Read an already verified host snapshot. No in-process native probe.
      if (qualified(verifyWindows(root))) {
        const caption = require('./caption.cjs').createWindowsCaptioner({
          enabled: true, nodePath: path.join(root, 'node.exe'),
          worker: path.join(root, 'worker.cjs'), spawnWorker
        });
        return { device: 'windows', caption };
      }
    } catch {
      // Missing or incompatible installation. CPU still needs separate approval.
    }
  }
  // Only a primary portable route may default to CPU after opt-in.
  const cpuAllowed = allowCpu === undefined ? !pilot : allowCpu === true;
  if (!cpuAllowed) return;
  const root = path.join(resourcesPath, 'caption');
  try {
    if (pilot && !qualified(verifyCpu?.(root))) return;
    const caption = load(path.join(root, 'caption.cjs')).createCaptioner({
      enabled: true, nodePath: path.join(root, windows ? 'node.exe' : 'node')
    });
    if (typeof caption === 'function') return { device: 'cpu', caption };
  } catch {
    // A broken portable pack leaves the handlers available for manual editing.
  }
}

exports.startImages = function startImages(ipcMain, settings) {
  const adapter = select(settings);
  const { makePreview } = settings;
  const describe = async (handle, options) => {
    if (!adapter) return;
    const image = await makePreview(handle, options.signal);
    if (!options.signal.aborted) return adapter.caption(image, options);
  };
  return exports.createAuthorizer(install(ipcMain, describe, adapter?.device));
};

exports.createAuthorizer = function createAuthorizer(grant) {
  const active = new WeakMap();
  const events = ['did-start-navigation', 'render-process-gone', 'destroyed'];
  return function authorizeEditor(win, allowedAssets) {
    const wc = win.webContents;
    active.get(wc)?.();
    const revoke = grant(wc, allowedAssets);
    function cleanup() {
      if (active.get(wc) !== cleanup) return;
      active.delete(wc);
      for (const name of events) wc.removeListener(name, cleanup);
      revoke();
    }
    active.set(wc, cleanup);
    // Conservative: even subframe navigation invalidates the grant.
    for (const name of events) wc.once(name, cleanup);
    return cleanup;
  };
};
