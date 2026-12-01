const { contextBridge, ipcRenderer } = require('electron');

contextBridge.exposeInMainWorld('__fcodegramBridge', {
  getConfig: () => ipcRenderer.invoke('fc:getConfig'),
  saveConfig: (cfg) => ipcRenderer.invoke('fc:saveConfig', cfg),
  getDeleted: () => ipcRenderer.invoke('fc:getDeleted'),
  saveDeleted: (list) => ipcRenderer.invoke('fc:saveDeleted', list),
});
