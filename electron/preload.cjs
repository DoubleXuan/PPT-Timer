const { contextBridge, ipcRenderer } = require('electron');

contextBridge.exposeInMainWorld('versions', {
    node: () => process.versions.node,
    chrome: () => process.versions.chrome,
    electron: () => process.versions.electron,
    onPPTStatusChange: (callback) => {
        const handler = (_event, value) => callback(value);
        ipcRenderer.on('ppt-status-change', handler);
        return () => ipcRenderer.removeListener('ppt-status-change', handler);
    },
});
