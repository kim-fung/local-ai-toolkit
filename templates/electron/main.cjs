const { app, BrowserWindow, ipcMain } = require('electron');
const path = require('node:path');
const { pathToFileURL } = require('node:url');
const { goal, example, answer, model } = require('./desk.cjs');

app.whenReady().then(() => {
  const page = path.join(__dirname, 'index.html');
  const window = new BrowserWindow({ width: 680, height: 540, autoHideMenuBar: true,
    webPreferences: { preload: path.join(__dirname, 'preload.cjs'), sandbox: true,
      contextIsolation: true, nodeIntegration: false, partition: 'desk' }
  });
  const host = window.webContents;
  host.setWindowOpenHandler(() => ({ action: 'deny' }));
  host.on('will-navigate', event => event.preventDefault());
  host.session.setPermissionRequestHandler((_contents, _permission, callback) => callback(false));
  host.session.setPermissionCheckHandler(() => false);
  function trusted(event) {
    if (event.sender !== host || event.senderFrame !== host.mainFrame || event.senderFrame.url !== pathToFileURL(page).href) {
      throw Error('Invalid sender');
    }
  }
  ipcMain.handle('desk:setup', event => {
    trusted(event);
    return { goal, example, local: goal === 'chat' && model !== undefined };
  });
  let busy = false;
  ipcMain.handle('desk:ask', async (event, text) => {
    trusted(event);
    if (busy) throw Error('Busy');
    busy = true;
    try { return await answer(goal, text, model); } finally { busy = false; }
  });
  return window.loadFile(page);
}).catch(() => app.exit(1));
app.on('window-all-closed', () => app.quit());
