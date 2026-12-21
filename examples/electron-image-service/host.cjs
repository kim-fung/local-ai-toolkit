const { isAbsolute, join } = require('node:path');
const { install } = require('./service.cjs');

// Keep this module in the base app. Only the optional pack lives outside ASAR.
exports.startImages = function startImages(ipcMain, { optedIn, resourcesPath,
  makePreview, load = require }) {
  let describe = async () => undefined;
  if (optedIn === true && typeof makePreview === 'function' &&
      typeof resourcesPath === 'string' && isAbsolute(resourcesPath)) {
    try {
      const root = join(resourcesPath, 'caption');
      const caption = load(join(root, 'caption.cjs')).createCaptioner({
        enabled: true,
        nodePath: join(root, process.platform === 'win32' ? 'node.exe' : 'node')
      });
      describe = async (handle, options) => {
        const image = await makePreview(handle, options.signal);
        if (!options.signal.aborted) return caption(image, options);
      };
    } catch {
      // An absent or broken optional pack leaves authorized requests unavailable.
    }
  }
  return exports.createAuthorizer(install(ipcMain, describe));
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
