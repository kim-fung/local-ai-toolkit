// Install once per main process. Only trusted host code receives grant().
exports.install = function install(ipcMain, describeLocal, device = 'cpu') {
  const grants = new WeakMap();
  let running = 0;
  let retained = 0;
  const token = value => typeof value === 'string' && /^[A-Za-z0-9_-]{1,64}$/.test(value);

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
    if (!grant || extra.length || !token(id) || !grant.assets.has(id)) {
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
      caption = await describeLocal(grant.assets.get(id), { signal: job.signal, device });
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

  function release(sender, entry) {
    if (grants.get(sender) !== entry) return;
    grants.delete(sender);
    retained -= entry.assets.size;
    entry.assets.clear();
    cancel(entry);
  }

  return function grant(sender, assets) {
    const previous = grants.get(sender);
    if (previous) release(sender, previous);
    // Reject the whole grant on overflow. Never retain pixels, callbacks or paths.
    const snapshot = new Map();
    for (const [id, handle] of assets) {
      if (!token(id) || !token(handle) || retained + snapshot.size >= 4096) {
        snapshot.clear();
        break;
      }
      snapshot.set(id, handle);
    }
    retained += snapshot.size;
    const entry = { frame: sender.mainFrame, assets: snapshot, current: null };
    grants.set(sender, entry);
    return () => release(sender, entry);
  };
};
