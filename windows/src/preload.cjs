const { contextBridge, ipcRenderer } = require('electron');

const handlers = Object.fromEntries(['hitRegions', 'windowShape', 'popoverOpen', 'preferenceChanged', 'restartCompanion']
  .map(name => [name, { postMessage: data => ipcRenderer.send(`overlay:${name}`, data) }]));
// Match the WKWebView bridge used by the shared overlay.
contextBridge.exposeInMainWorld('webkit', { messageHandlers: handlers });
