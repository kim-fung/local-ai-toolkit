const { contextBridge, ipcRenderer } = require('electron');
contextBridge.exposeInMainWorld('desk', {
  setup: () => ipcRenderer.invoke('desk:setup'),
  ask: text => ipcRenderer.invoke('desk:ask', text)
});
