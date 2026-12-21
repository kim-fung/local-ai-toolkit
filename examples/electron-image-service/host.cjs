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
