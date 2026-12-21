exports.createAuthorizer = function createAuthorizer(grant) {
  return function authorizeEditor(win, allowedAssets) {
    const wc = win.webContents;
    const revoke = grant(wc, allowedAssets);
    // Conservative: even subframe navigation invalidates the grant.
    wc.once('did-start-navigation', revoke);
    wc.once('render-process-gone', revoke);
    wc.once('destroyed', revoke);
    return revoke;
  };
};
