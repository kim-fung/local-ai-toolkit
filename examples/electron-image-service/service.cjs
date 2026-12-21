// Install once per main process. Only trusted host code receives grant().
exports.install = function install(ipcMain, describeLocal) {
  const grants = new WeakMap();
  let running = 0;

  function authorized(sender, frame) {
    const grant = grants.get(sender);
    if (!grant || !frame || sender.isDestroyed() || frame !== grant.frame ||
        frame !== sender.mainFrame || frame.origin !== 'app://editor' ||
        frame.url !== 'app://editor/index.html') return;
    return grant;
  }

  function cancel(grant) {
    const job = grant.current;
    grant.current = null;
    job?.abort();
  }

  ipcMain.handle('images:cancel', ({ sender, senderFrame }, ...args) => {
    const grant = authorized(sender, senderFrame);
    if (!grant || args.length) return { status: 'denied' };
    cancel(grant);
    return { status: 'cancelled' };
  });

  ipcMain.handle('images:describe', async ({ sender, senderFrame }, id, ...extra) => {
    const grant = authorized(sender, senderFrame);
    if (!grant || extra.length || typeof id !== 'string' ||
        !/^[A-Za-z0-9_-]{1,64}$/.test(id) || !grant.assets.has(id)) {
      return { status: 'denied' };
    }

    // Even a busy response supersedes the previous valid selection.
    cancel(grant);
    if (running >= 2) return { status: 'busy' };
    const job = new AbortController();
    grant.current = job;
    running++;
    let caption;
    try {
      caption = await describeLocal(grant.assets.get(id), { signal: job.signal, device: 'cpu' });
    } catch {
      // Do not serialize worker errors, paths or diagnostics to the renderer.
    } finally {
      running--; // Abort is advisory; only settlement frees capacity.
    }
    if (grant.current !== job || authorized(sender, senderFrame) !== grant) {
      return { status: 'cancelled' };
    }
    grant.current = null;
    if (typeof caption !== 'string' || !caption.trim() || caption.length > 500) {
      return { status: 'unavailable' };
    }
    return { status: 'ok', caption };
  });

  return function grant(sender, assets) {
    const previous = grants.get(sender);
    if (previous) cancel(previous);
    const entry = { frame: sender.mainFrame, assets: new Map(assets), current: null };
    grants.set(sender, entry);
    return function revoke() {
      if (grants.get(sender) !== entry) return;
      grants.delete(sender);
      cancel(entry);
    };
  };
};
